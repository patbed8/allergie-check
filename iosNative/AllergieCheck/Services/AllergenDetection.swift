// AllergenDetection.swift — Allergen detection from the catalog and profile synonyms

import Foundation

// MARK: - Text normalization

/// Lowercase, no accents, "œ" as "oe", straight apostrophes.
func normalizeText(_ text: String) -> String {
    text.lowercased()
        .replacingOccurrences(of: "œ", with: "oe")
        .replacingOccurrences(of: "’", with: "'")
        .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_CA"))
}

private func replace(_ pattern: String, in text: String, with template: String) -> String {
    text.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
}

// MARK: - Term matching

/// Check if a term appears as whole words, in singular or plural form.
/// Any character other than a letter or digit is a boundary ("lait/milk", "[sulfites]", "soya*").
func keywordInText(_ keyword: String, text: String) -> Bool {
    containsTerm(keyword, in: normalizeText(text))
}

/// Same check, on text that is already normalized.
private func containsTerm(_ term: String, in text: String) -> Bool {
    guard let pattern = termPattern(term) else { return false }
    return text.range(of: pattern, options: .regularExpression) != nil
}

/// Pattern for normalized text: whole words, singular or plural.
private func termPattern(_ term: String) -> String? {
    let words = normalizeText(term)
        .split(whereSeparator: { $0.isWhitespace || $0 == "-" })
        .map { wordPattern(String($0)) }
    // "thé" without its accent is the English "the": see teaPattern
    guard !words.isEmpty, normalizeText(term) != "the" else { return nil }
    return "(?<![a-z0-9])" + words.joined(separator: #"[\s-]+"#) + "(?![a-z0-9])"
}

/// Words that cannot be an ingredient on their own: a name that holds one is never two
/// ingredients that lost their comma.
private let linkWords: Set<String> = ["de", "du", "des", "la", "le", "les", "a", "au", "aux", "en", "of", "for", "from", "with",
                                      "sweet", "douce", "bell", "chiche", "prickly"]

/// Pattern for the name of another food. A lost comma at the end of a line ("cherry / tomato")
/// must not hide a real food, so a line break is accepted only next to a link word ("pommes de / terre").
private func otherFoodPattern(_ name: String) -> String? {
    let words = normalizeText(name).split(whereSeparator: { $0.isWhitespace || $0 == "-" }).map(String.init)
    guard var pattern = words.first.map(wordPattern) else { return nil }
    for (previous, word) in zip(words, words.dropFirst()) {
        let linked = [previous, word].contains { linkWords.contains($0) || $0.hasPrefix("d'") || $0.hasPrefix("l'") }
        pattern += (linked ? #"[\s-]+"# : #"[ \t-]+"#) + wordPattern(word)
    }
    return "(?<![a-z0-9])" + pattern + "(?![a-z0-9])"
}

/// "thé" is the only term searched with its accent, in the original text.
private let teaPattern = #"(?<!\p{L})th(?:é|e\u0301)s?(?!\p{L})"#

private func isTea(_ term: String) -> Bool { term.lowercased() == "thé" }

/// Keep in sync with word_pattern in tools/food-names/build_food_names.py.
private func wordPattern(_ word: String) -> String {
    // "maïs" is not a plural: without its "s" it would match the month of May
    if word == "mais" { return word }
    let base = word.count > 3 && word.hasSuffix("s") ? String(word.dropLast()) : word
    let escaped = NSRegularExpression.escapedPattern(for: base)
    // cherry / cherries
    if base.hasSuffix("y"), let previous = base.dropLast().last, !"aeiou".contains(previous) {
        return NSRegularExpression.escapedPattern(for: String(base.dropLast())) + "(?:y|ies?)"
    }
    // poireau / poireaux, chou / choux
    if base.hasSuffix("eau") || base.hasSuffix("eu") || base.hasSuffix("ou") { return escaped + "[xs]?" }
    // tomato / tomatoes, peach / peaches. Not for every word: "cod" must not match "code".
    if ["o", "s", "x", "z", "ch", "sh"].contains(where: base.hasSuffix) { return escaped + "(?:s|es?)?" }
    return escaped + "s?"
}

// MARK: - "Free of" claims

/// Claims about these substances say nothing about the rest of the family:
/// lactose-free milk still contains milk proteins.
private let partialClaims: Set<String> = Set(
    ["lactose", "caséine", "casein", "blanc d'oeuf", "jaune d'oeuf", "egg white", "egg yolk",
     "beurre d'arachide", "peanut butter", "farine de blé", "wheat flour"].map(AllergenCatalog.normalize))

/// Substances whose "free of" claim clears an ingredient for this entry.
private func clearingClaims(for entry: String) -> [String] {
    let own = AllergenCatalog.normalize(entry)
    let family = (AllergenCatalog.family(for: entry)?.aliases ?? [])
        .map(AllergenCatalog.normalize)
        .filter { !partialClaims.contains($0) }
    return Array(Set([own] + family)).filter { !$0.isEmpty }
}

/// Handle "sans X", "X-free" and "free of X" in normalized text.
/// - The claim itself is always removed, so "sans gluten" never counts as gluten.
/// - The ingredient it describes is removed only when the claim is about this entry:
///   "avoine sans gluten" is cleared for gluten, "lait sans lactose" is not cleared for milk.
func removeFreeOfClaims(_ text: String, for entry: String) -> String {
    var result = text
    for claim in clearingClaims(for: entry).sorted(by: { $0.count > $1.count }) {
        let name = claim.split(separator: " ")
            .map { NSRegularExpression.escapedPattern(for: String($0)) + "s?" }
            .joined(separator: #"[\s-]+"#)
        // The description stays inside the same ingredient and is at most 4 words long.
        result = replace(#"(?:[a-z0-9'-]+[ \t]+){0,4}\b(?:sans|free (?:of|from))\s+"# + name + #"(?![a-z0-9])"#,
                         in: result, with: " ")
        result = replace(#"(?<![a-z0-9])"# + name + #"[\s-]+free(?![a-z0-9])(?!-?\s*(?:range|run))(?:[ \t]+[a-z0-9'-]+){0,4}"#,
                         in: result, with: " ")
    }
    result = replace(#"\b(?:sans|free (?:of|from))\s+(?:traces?\s+d(?:e\s+|'))?[a-z0-9]+(?:\s+ni\s+[a-z0-9]+)*"#,
                     in: result, with: " ")
    result = replace(#"[a-z0-9]+[\s-]+free\b(?!-?\s*(?:range|run))"#, in: result, with: " ")
    return result
}

// MARK: - Compound phrase neutralization

/// Foods whose name borrows an allergen word: the misleading word is replaced by "_",
/// the rest is kept ("beurre d'arachide" still triggers peanut, but not milk).
private let misleadingCompounds: [(pattern: String, template: String)] = {
    // Only names that cannot describe a mix with the real food. The words of a name without "de"
    // stay on one line and singular: "almonds milk" or "cocoa / butter" may be two ingredients.
    let plants = "arachides?|cacahuetes?|cacahouetes?|pinottes?|amandes?|cajou|noisettes?|pistaches?|noix|pacanes?|macadamia"
        + "|soya|soja|avoine|riz|coco|karite|sesame|tournesol|chanvre|quinoa"
        + "|millet|teff|amarante|sarrasin|orge|ble|epeautre|kamut|souchet|lin|lupin|pois"
    let plantsEN = "peanut|almond|cashew|hazelnut|pistachio|walnut|pecan|macadamia|macadamia nut|nut"
        + "|soy|soya|oat|rice|coconut|sesame|sunflower|hemp|pea|quinoa|millet|flax|buckwheat|tiger nut"
    let otherGrains = "mais|riz|manioc|millet|sarrasin|quinoa|sorgho|pois chiches?|lentilles?|chou-fleur|konjac"
    let otherGrainsEN = "corn|maize|rice|cassava|millet|buckwheat|quinoa|sorghum|chickpea|lentil"
    let vegetables = "aubergines?|tomates?|courgettes?|courges?|algues?|champignons?|poivrons?|betteraves?"
    let pastry = "tarts?|tartlets?|cookies?|toffees?|cakes?|croissants?|biscuits?|shortbreads?|crunch|caramels?|sauces?|chicken"
    return [
        // Also tolerates OCR typos such as "pommes de ierre"
        (#"\bpommes?(\s+de\s+\S*erres?\b)"#, "_$1"),

        // Milk
        (#"\blaits?(\s+(?:de\s+|d')(?:"# + plants + #"|magnesie)\b)"#, "_$1"),
        (#"\bbeurres?(\s+(?:de\s+|d')(?:"# + plants
            + #"|cacao|pommes?|erable|citrouilles?|courges?|mangues?|kokum|illipe|chataignes?|marrons?)\b)"#, "_$1"),
        // Not nuts or vegetables: almond cream and pumpkin soup are made with real butter or cream
        (#"\bcremes?(\s+(?:de\s+|d')(?:coco|soja|soya|avoine|riz|cajou|marrons?|chataignes?|cassis|menthe|tartre)\b)"#, "_$1"),
        (#"\b((?:"# + plantsEN + #")[ \t]+)milks?\b(?![ \t]+(?:chocolate|powder|solids|cheese|fat|protein|ingredients|crumb))"#, "$1_"),
        (#"\b(peanut[ \t]+)butters?\b"#, "$1_"),
        // "pecan butter tarts", "almond butter cookies": the butter is real
        (#"\b((?:"# + plantsEN + #"|cocoa|cacao|shea|apple|maple|pumpkin|chestnut|mango|kokum|illipe)[ \t]+)butters?\b(?![ \t]+(?:"#
            + pastry + #")\b)"#, "$1_"),
        (#"\b((?:coconut|soy|soya|oat|rice|cashew)[ \t]+)creams?\b(?![ \t]+(?:pies?|fillings?|cheese|"# + pastry + #")\b)"#, "$1_"),
        (#"\bcream(\s+of\s+(?:tartar|wheat|rice|coconut)\b)"#, "_$1"),
        (#"\bcream([ \t]+soda\b)"#, "_$1"),
        (#"\bmilk([ \t]+thistle\b)"#, "_$1"),
        (#"\bmilk(\s+of\s+magnesia\b)"#, "_$1"),
        (#"\bbutter([ \t]+(?:beans?|lettuces?)\b)"#, "_$1"),
        (#"\b(haricots?[ \t]+)beurres?\b"#, "$1_"),
        (#"\bbeurres?([ \t]+(?:bosc|hardy)\b)"#, "_$1"),
        (#"\b(franche[\s-]+)comte\b"#, "$1_"),
        (#"\bfromages?(\s+de\s+tetes?\b)"#, "_$1"),
        (#"\b(tetes?\s+)fromagees?\b"#, "$1_"),
        (#"\b(head[ \t]+)cheeses?\b"#, "$1_"),
        (#"\b((?:bean|soy|soya|tofu)[ \t]+)curds?\b"#, "$1_"),
        (#"\bkefir(\s+d'eau\b)"#, "_$1"),

        // Nuts
        (#"\bnoix(\s+(?:de\s+(?:coco|muscade|kola|cola|karite|palme|palmiste|veau|boeuf|jambon|ginkgo|lotus|lavage"#
            + #"|(?:saint|st)[\s-]jacques|petoncles?)|tigrees?)\b)"#, "_$1"),
        (#"\b((?:kola|cola|shea|palm|tiger|ginkgo|lotus|fox)[ \t]+)nuts?\b(?![ \t]+(?:butter|milk))"#, "$1_"),

        // Wheat, oats, gluten
        (#"\bbles?(\s+(?:d'inde|noirs?)\b)"#, "_$1"),
        (#"\b(?:semoule|couscous|chapelure|boulgour)s?(\s+de\s+(?:"# + otherGrains + #")\b)"#, "_$1"),
        (#"\b((?:"# + otherGrainsEN + #")[ \t]+)semolina\b"#, "$1_"),
        (#"\bgruau(\s+de\s+(?:ble|sarrasin|mais|riz|seigle)\b)"#, "_$1"),
        (#"\bbieres?(\s+(?:d'epinette|de\s+gingembre|de\s+racinette)\b)"#, "_$1"),
        (#"\b((?:root|ginger|spruce|birch)[ \t]+)beers?\b"#, "$1_"),

        // Fish and shellfish
        (#"\bcaviars?(\s+(?:de\s+|d')(?:"# + vegetables + #")\b)"#, "_$1"),
        (#"\b((?:eggplant|aubergine|tomato|zucchini|squash|seaweed|mushroom|cowboy|texas)[ \t]+)caviars?\b"#, "$1_"),
        (#"\b(groseilles?\s+a\s+)maquereaux?\b"#, "$1_"),
        (#"\b((?:prairie|rocky\s+mountain|vegetable)[ \t]+)oysters?\b"#, "$1_"),
        (#"\boyster([ \t]+(?:mushrooms?|plants?|crackers?)\b)"#, "_$1"),
        (#"\b(pleurotes?\s+en\s+)huitres?\b"#, "$1_"),
        (#"\broe([ \t]+deers?\b)"#, "_$1"),
        (#"\btourteaux?(\s+(?:de\s+(?:soja|soya|tournesol|colza|lin)|fromagers?)\b)"#, "_$1"),
    ]
}()

/// Works on normalized text.
func neutralizeCompounds(_ text: String) -> String {
    misleadingCompounds.reduce(text) { replace($1.pattern, in: $0, with: $1.template) }
}

// MARK: - "May contain" statements

/// Normalized copy of a text, with the original position of each of its characters.
private struct PositionedText {
    private(set) var text = ""
    private(set) var positions: [Range<String.Index>] = []

    init(_ original: String) {
        for index in original.indices {
            let piece = normalizeText(String(original[index]))
            text += piece
            positions += Array(repeating: index..<original.index(after: index), count: piece.count)
        }
    }

    /// Where a pattern is, in number of characters.
    func offsets(_ pattern: String) -> [Range<Int>] {
        var found: [Range<Int>] = []
        var start = text.startIndex
        while start < text.endIndex,
              let range = text.range(of: pattern, options: .regularExpression, range: start..<text.endIndex),
              !range.isEmpty {
            found.append(text.distance(from: text.startIndex, to: range.lowerBound)
                ..< text.distance(from: text.startIndex, to: range.upperBound))
            start = range.upperBound
        }
        return found
    }

    /// The same place in the original text.
    func original(_ range: Range<Int>) -> Range<String.Index>? {
        guard !range.isEmpty, range.upperBound <= positions.count else { return nil }
        return positions[range.lowerBound].lowerBound..<positions[range.upperBound - 1].upperBound
    }
}

/// Start of a statement about possible contact, in normalized text.
private let traceStart: String = {
    let places = "usine|etablissement|installations?|atelier|equipements?|lignes?|chaines?|facility|facilities|plant|equipment|lines?"
    return #"\b(?:peu(?:t|vent)\s+(?:aussi\s+|egalement\s+)?contenir|may\s+(?:also\s+)?contain"#
        + #"|(?<!sans )(?<!pas de )(?<!aucune )(?<!free of )(?<!free from )(?<!no )(?<!without )traces?\s+(?:de\s|d'|of\s)"#
        + #"|(?:fabrique|produit|prepare|transforme|emballe|conditionne)e?s?\s+(?:dans|sur)\s+(?:[a-z'-]+\s+){0,3}(?:"# + places + #")\b"#
        + #"|(?:made|manufactured|produced|prepared|processed|packaged|packed)\s+(?:in|on)\s+(?:[a-z'-]+\s+){0,3}(?:"# + places + #")\b)"#
}()

/// Another part of the label starts here.
private let traceEnd = #"(?<!qui )(?<!that )\b(?:ingredients?\s*[:/(]|contient\b|contains\b|valeurs?\s+nutritives?\b|nutrition\s+facts\b"#
    + #"|meilleur\s+avant\b|best\s+before\b|conserver\b|store\s+in\b|keep\s+(?:refrigerated|frozen|in)\b|produit\s+du\b|product\s+of\b)"#

/// Where the "may contain" statements are in a text.
/// In doubt a statement ends early: what follows then counts as an ingredient, the stronger alert.
func traceStatements(in text: String) -> [Range<String.Index>] {
    guard normalizeText(text).range(of: traceStart, options: .regularExpression) != nil else { return [] }
    let positioned = PositionedText(text)
    let starts = positioned.offsets(traceStart)
    let characters = Array(positioned.text)
    let nextParts = positioned.offsets(traceEnd).map(\.lowerBound)
    var statements: [Range<String.Index>] = []
    var covered = 0

    for start in starts where start.lowerBound >= covered {
        let limit = nextParts.first { $0 >= start.upperBound } ?? characters.count
        // Inside a list ("sucre, peut contenir des noix, lait"), a comma can go back to the ingredients
        let insideList = characters[..<start.lowerBound].last { !$0.isWhitespace } == ","
        var end = start.upperBound
        var depth = 0
        scan: while end < limit {
            let next: Character = end + 1 < characters.count ? characters[end + 1] : " "
            switch characters[end] {
            case "(", "[":
                depth += 1
            case ")", "]":
                if depth == 0 { break scan }
                depth -= 1
            case ".", ";", "!":
                if next.isWhitespace { break scan }
            case "\n":
                let previous = characters[..<end].last { !$0.isWhitespace }
                if previous != "," && previous != ":" { break scan }
            case "," where insideList && depth == 0:
                let rest = String(characters[(end + 1)...].prefix(8))
                if rest.range(of: #"^\s*(?:de |des |du |d'|et |ou |and |or )"#, options: .regularExpression) == nil { break scan }
            default:
                break
            }
            end += 1
        }
        covered = end
        if let range = positioned.original(start.lowerBound..<end) { statements.append(range) }
    }
    return statements
}

/// Separates what a product contains from what it may contain.
func splitTraces(_ text: String) -> (ingredients: String, traces: String) {
    let statements = traceStatements(in: text)
    guard !statements.isEmpty else { return (text, "") }
    var ingredients = ""
    var current = text.startIndex
    for range in statements {
        ingredients += text[current..<range.lowerBound] + ". "
        current = range.upperBound
    }
    ingredients += text[current...]
    return (ingredients, statements.map { String(text[$0]) }.joined(separator: ". "))
}

/// False when a text has no ingredient: empty, or only a "may contain" statement.
func hasIngredients(_ text: String?) -> Bool {
    splitTraces(text ?? "").ingredients.contains { $0.isLetter }
}

/// The ingredients read on a photo leave out the "may contain" statements: add them back.
func addingTraceStatements(to ingredients: String, from label: String) -> String {
    traceStatements(in: label).reduce(ingredients) { result, range in
        // A photo can lose the final period: keep a reasonable length
        let statement = label[range].prefix(250).trimmingCharacters(in: .whitespacesAndNewlines)
        return normalizeText(result).contains(normalizeText(statement)) ? result : result + "\n" + statement + "."
    }
}

// MARK: - Detection

/// Remove other foods whose name contains one of the entry's terms ("pomme de cajou" for "pomme").
private func removeOtherFoods(_ text: String, for entry: String) -> String {
    guard AllergenCatalog.family(for: entry) == nil else { return text }
    return (FoodNames.entry(for: entry)?.otherFoods ?? [])
        .compactMap(otherFoodPattern)
        .reduce(text) { replace($1, in: $0, with: " _ ") }
}

/// True if the ingredients contain this profile entry or one of its related names.
func ingredientsContain(_ entry: String, profile: Profile, text: String) -> Bool {
    let cleaned = removeFreeOfClaims(normalizeText(text), for: entry)
    // The user's own names are searched as is, even inside the name of another food.
    if profile.customTerms(for: entry).contains(where: { containsTerm($0, in: cleaned) }) { return true }
    let specific = removeOtherFoods(cleaned, for: entry)
    let neutralized = neutralizeCompounds(specific)
    return profile.baseSearchTerms(for: entry).contains { term in
        if isTea(term) { return text.range(of: teaPattern, options: [.regularExpression, .caseInsensitive]) != nil }
        // A name of several words ("noix de coco") is specific enough for the original text.
        return containsTerm(term, in: term.contains(" ") ? specific : neutralized)
    }
}

/// "en:sesame-seeds" as "sesame seeds"
private func tagName(_ tag: String) -> String {
    normalizeText(tag)
        .replacingOccurrences(of: #"^[a-z]{2}:"#, with: "", options: .regularExpression)
        .replacingOccurrences(of: "-", with: " ")
}

/// True if an Open Food Facts tag ("en:sesame-seeds") matches this profile entry.
/// - Parameter includeParent: for a single food ("amande"), also match its broader family ("nuts").
func tagMatches(_ tag: String, entry: String, profile: Profile, includeParent: Bool = false) -> Bool {
    let name = tagName(tag)
    var terms = profile.searchTerms(for: entry)
    if includeParent { terms += AllergenCatalog.parentLabelTerms(for: entry) }
    return terms.contains { containsTerm($0, in: name) }
}

/// Where the terms of an entry are in a text, to highlight them.
/// Skips the names that detection ignores ("pommes de terre" for "pomme").
func termRanges(for entry: String, profile: Profile, in text: String,
                extraTerms: [String] = []) -> [Range<String.Index>] {
    let positioned = PositionedText(text)
    let offsets = positioned.offsets
    let otherFoods = AllergenCatalog.family(for: entry) == nil ? FoodNames.entry(for: entry)?.otherFoods ?? [] : []
    let ignored = otherFoods.compactMap(otherFoodPattern).flatMap(offsets)
    let compounds = misleadingCompounds.flatMap { offsets($0.pattern) }
    let characters = Array(positioned.text)

    func ranges(_ terms: [String], filtered: Bool) -> [Range<Int>] {
        terms.flatMap { term -> [Range<Int>] in
            guard let pattern = termPattern(term) else { return [] }
            return offsets(pattern).filter { found in
                guard filtered else { return true }
                if ignored.contains(where: { $0.overlaps(found) }) { return false }
                return term.contains(" ") || !compounds.contains { compound in
                    compound.overlaps(found)
                        && !containsTerm(term, in: neutralizeCompounds(String(characters[compound])))
                }
            }
        }
    }

    var found = (ranges(profile.baseSearchTerms(for: entry) + extraTerms, filtered: true)
        + ranges(profile.customTerms(for: entry), filtered: false))
        .compactMap(positioned.original)
    if profile.baseSearchTerms(for: entry).contains(where: isTea) {
        var start = text.startIndex
        while let range = text.range(of: teaPattern, options: [.regularExpression, .caseInsensitive],
                                     range: start..<text.endIndex) {
            found.append(range)
            start = range.upperBound
        }
    }
    return found
}

/// The words of a label that explain an alert.
struct Evidence {
    var contained: [Range<String.Index>] = []
    var traces: [Range<String.Index>] = []
}

func evidence(for entry: String, profile: Profile, in text: String) -> Evidence {
    let statements = traceStatements(in: text)
    let separators: Set<Character> = [",", ";", ".", ":", "(", ")", "[", "]"]

    /// "sans noix" is not a reason for an alert
    func isClaim(_ range: Range<String.Index>) -> Bool {
        let start = text[..<range.lowerBound].lastIndex(where: separators.contains).map { text.index(after: $0) } ?? text.startIndex
        let end = text[range.upperBound...].firstIndex(where: separators.contains) ?? text.endIndex
        let cleaned = removeFreeOfClaims(normalizeText(String(text[start..<end])), for: entry)
        return !cleaned.contains(normalizeText(String(text[range])))
    }

    func inStatement(_ range: Range<String.Index>) -> Bool { statements.contains { $0.overlaps(range) } }

    var result = Evidence()
    result.contained = termRanges(for: entry, profile: profile, in: text).filter { !inStatement($0) && !isClaim($0) }
    if !statements.isEmpty {
        result.traces = termRanges(for: entry, profile: profile, in: text,
                                   extraTerms: AllergenCatalog.parentGenericTerms(for: entry))
            .filter { inStatement($0) && !isClaim($0) }
    }
    return result
}

/// The words themselves, without repetition and in the order of the label.
/// A word inside a longer name is left out.
func evidenceWords(_ ranges: [Range<String.Index>], in text: String) -> [String] {
    var seen = Set<String>()
    return ranges
        .filter { range in
            !ranges.contains { $0 != range && $0.lowerBound <= range.lowerBound && $0.upperBound >= range.upperBound }
        }
        .sorted { $0.lowerBound < $1.lowerBound }
        .map { text[$0].split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased() }
        .filter { seen.insert(normalizeText($0)).inserted }
}

/// True if a "may contain" statement concerns this profile entry.
private func tracesContain(_ entry: String, profile: Profile, text: String, tags: [String]) -> Bool {
    if ingredientsContain(entry, profile: profile, text: text) { return true }
    let general = AllergenCatalog.parentGenericTerms(for: entry)
    let cleaned = neutralizeCompounds(removeFreeOfClaims(normalizeText(text), for: entry))
    if general.contains(where: { containsTerm($0, in: cleaned) }) { return true }
    return tags.contains { tag in
        tagMatches(tag, entry: entry, profile: profile) || general.contains { containsTerm($0, in: tagName(tag)) }
    }
}

/// Run detection across all profiles. Returns only profiles with at least one detection.
/// "May contain" statements are reported apart, as traces, unless the profile turned them off.
func detectAllProfiles(_ profiles: [Profile], ingredientsText: String?, allergenTags: [String]?,
                       tracesTags: [String]? = nil) -> [DetectionResult] {
    let (text, traces) = splitTraces(ingredientsText ?? "")
    let tags = allergenTags ?? []
    // Without ingredients, the tags are all we have: stay on the safe side.
    let noIngredients = !text.contains { $0.isLetter }

    return profiles.compactMap { profile in
        func detected(_ entries: [String]) -> [String] {
            entries.filter { entry in
                ingredientsContain(entry, profile: profile, text: text)
                    || tags.contains { tagMatches($0, entry: entry, profile: profile, includeParent: noIngredients) }
            }
        }
        func possible(_ entries: [String], except found: [String]) -> [String] {
            guard profile.alertTraces else { return [] }
            return entries.filter { entry in
                !found.contains(entry) && tracesContain(entry, profile: profile, text: traces, tags: tracesTags ?? [])
            }
        }
        let allergies = detected(profile.allergies)
        let intolerances = detected(profile.intolerances)
        let result = DetectionResult(
            profileId: profile.id,
            profileName: profile.name,
            detectedAllergies: allergies,
            detectedIntolerances: intolerances,
            traceAllergies: possible(profile.allergies, except: allergies),
            traceIntolerances: possible(profile.intolerances, except: intolerances)
        )
        return result.hasDetections ? result : nil
    }
}

// MARK: - AI merge

/// True when two names are the same entry ("pommes" and "apple"), not when one contains the other.
func isSameEntry(_ first: String, _ second: String) -> Bool {
    if AllergenCatalog.normalize(first) == AllergenCatalog.normalize(second) { return true }
    if let family = AllergenCatalog.family(for: first) { return family.id == AllergenCatalog.family(for: second)?.id }
    return FoodNames.isSameFood(first, second)
}

/// The AI can invent a finding: it counts only when the text confirms it for this profile.
/// Entries with verified names need a whole word, so potatoes never confirm "pomme".
private func textConfirms(_ entry: String, profile: Profile, text: String) -> Bool {
    if profile.source(for: entry) != .none {
        return ingredientsContain(entry, profile: profile, text: text)
    }
    let cleaned = neutralizeCompounds(removeFreeOfClaims(normalizeText(text), for: entry))
    return profile.searchTerms(for: entry).contains { cleaned.contains(normalizeText($0)) }
}

/// Merges keyword-detection results with AI-detected allergens.
/// AI findings already caught by keywords are skipped. New findings are added as aiOnly.
func mergeWithAIFindings(
    keywordResults: [DetectionResult],
    aiDetected: [String],
    profiles: [Profile],
    ingredientsText: String
) -> [DetectionResult] {
    // A "may contain" statement must not confirm an ingredient
    let ingredients = splitTraces(ingredientsText).ingredients
    let found = aiDetected.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }

    return profiles.compactMap { profile in
        // Two profiles may share a name: the entries must match too
        var result = keywordResults.first {
            ($0.profileId.isEmpty || $0.profileId == profile.id) && $0.profileName == profile.name
                && Set($0.detectedAllergies).isSubset(of: profile.allergies)
                && Set($0.detectedIntolerances).isSubset(of: profile.intolerances)
        }
            ?? DetectionResult(profileId: profile.id, profileName: profile.name, detectedAllergies: [], detectedIntolerances: [])
        func added(_ entries: [String], _ caught: [String]) -> [String] {
            entries.filter { entry in
                !caught.contains(entry) && found.contains { isSameEntry($0, entry) }
                    && textConfirms(entry, profile: profile, text: ingredients)
            }
        }
        result.aiOnlyAllergies = added(profile.allergies, result.detectedAllergies)
        result.aiOnlyIntolerances = added(profile.intolerances, result.detectedIntolerances)
        result.traceAllergies.removeAll(where: result.aiOnlyAllergies.contains)
        result.traceIntolerances.removeAll(where: result.aiOnlyIntolerances.contains)
        return result.hasDetections ? result : nil
    }
}

// MARK: - Whole product

/// The result for a product: the keywords, plus what the AI found when the text confirms it.
func checkProduct(_ product: OFFProduct, aiFound: [String] = [], profiles: [Profile]) -> [DetectionResult] {
    let results = detectAllProfiles(profiles, ingredientsText: product.ingredientsText,
                                    allergenTags: product.allergensTags, tracesTags: product.tracesTags)
    guard !aiFound.isEmpty else { return results }
    return mergeWithAIFindings(keywordResults: results, aiDetected: aiFound, profiles: profiles,
                               ingredientsText: product.ingredientsText ?? "")
}

/// A word to highlight in the ingredients, with everyone it concerns.
struct LabelMark: Equatable {
    var range: Range<String.Index>
    /// Named only in a "may contain" statement.
    let isTrace: Bool
    var people: [String]
    var entries: [String]
}

/// The link behind a highlighted word: "allergiecheck://word/3".
enum MarkLink {
    static func url(for index: Int) -> URL? { URL(string: "allergiecheck://word/\(index)") }

    static func index(of url: URL) -> Int? {
        url.scheme == "allergiecheck" ? Int(url.lastPathComponent) : nil
    }
}

/// The words that explain the alerts, in the order of the text. They never overlap.
func labelMarks(in text: String, results: [DetectionResult], profiles: [Profile]) -> [LabelMark] {
    var found: [LabelMark] = []
    for result in results {
        guard let profile = profiles.first(where: { $0.id == result.profileId }) else { continue }
        func add(_ ranges: [Range<String.Index>], _ entry: String, isTrace: Bool) {
            found += ranges.map { LabelMark(range: $0, isTrace: isTrace, people: [profile.name], entries: [entry]) }
        }
        for entry in result.contained.removingDuplicates() {
            let words = evidence(for: entry, profile: profile, in: text)
            add(words.contained, entry, isTrace: false)
            if profile.alertTraces { add(words.traces, entry, isTrace: true) }
        }
        for entry in result.traces.removingDuplicates() {
            add(evidence(for: entry, profile: profile, in: text).traces, entry, isTrace: true)
        }
    }

    // Longer names first, so that "beurre d'arachide" is not cut by "beurre"
    let sorted = found.enumerated().sorted { first, second in
        let lengths = (text[first.element.range].count, text[second.element.range].count)
        return lengths.0 == lengths.1 ? first.offset < second.offset : lengths.0 > lengths.1
    }.map(\.element)

    var marks: [LabelMark] = []
    for mark in sorted {
        if let index = marks.firstIndex(where: { $0.range.overlaps(mark.range) }) {
            marks[index].people = (marks[index].people + mark.people).removingDuplicates()
            marks[index].entries = (marks[index].entries + mark.entries).removingDuplicates()
        } else {
            marks.append(mark)
        }
    }
    return marks.sorted { $0.range.lowerBound < $1.range.lowerBound }
}

// MARK: - Array helper

extension Array where Element: Hashable {
    func removingDuplicates() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
