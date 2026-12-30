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
    let plants = "arachides?|cacahuetes?|cacahouetes?|pinottes?|amandes?|cajou|noisettes?|pistaches?|noix|pacanes?|macadamia"
        + "|soya|soja|avoine|riz|coco|cacao|karite|sesame|tournesol|chanvre|chataignes?|marrons?|cassis|menthe|quinoa"
        + "|millet|teff|amarante|sarrasin|orge|ble|epeautre|kamut|souchet|lin|lupin|cereales|legumineuses"
    // Not with "crème": "crème de citrouille" is often a soup made with real cream
    let plantsNotCream = "pois|pommes?|mais|erable|citrouilles?|courges?|bananes?|mangues?|kokum|illipe|magnesie"
    let plantsEN = "peanuts?|almonds?|cashews?|hazelnuts?|pistachios?|walnuts?|pecans?|macadamias?|macadamia nuts?|nuts?"
        + "|soy|soya|oats?|rice|coconuts?|cocoa|cacao|shea|sesame|sunflower|hemp|peas?|quinoa|millet|flax|buckwheat|tiger nut"
    let butterOnlyEN = "apples?|maple|pumpkin|chestnuts?|mango|kokum|illipe"
    let otherGrains = "mais|riz|manioc|millet|sarrasin|quinoa|sorgho|pois chiches?|lentilles?|chou-fleur|konjac"
    let otherGrainsEN = "corn|maize|rice|cassava|millet|buckwheat|quinoa|sorghum|chickpeas?|lentils?|cauliflower|konjac"
    let vegetables = "aubergines?|tomates?|courgettes?|courges?|algues?|champignons?|poivrons?|betteraves?"
    return [
        // Also tolerates OCR typos such as "pommes de ierre"
        (#"\bpommes?(\s+de\s+\S*erres?\b)"#, "_$1"),

        // Milk
        (#"\b(?:beurre|lait|creme)s?(\s+(?:de\s+|d')(?:"# + plants + #")\b)"#, "_$1"),
        (#"\b((?:"# + plantsEN + #")\s+)(?:butter|milk|cream)s?\b(?!\s+(?:chocolate|powder|solids|cheese))"#, "$1_"),
        (#"\b(?:beurre|lait)s?(\s+(?:de\s+|d')(?:"# + plantsNotCream + #")\b)"#, "_$1"),
        (#"\b((?:"# + butterOnlyEN + #")\s+)butters?\b"#, "$1_"),
        (#"\bcreme(\s+de\s+tartre\b)"#, "_$1"),
        (#"\bcream(\s+of\s+(?:tartar|wheat|rice|coconut)\b)"#, "_$1"),
        (#"\bcream(\s+soda\b)"#, "_$1"),
        (#"\bmilk(\s+(?:thistle|of\s+magnesia)\b)"#, "_$1"),
        (#"\bbutter(\s+(?:beans?|lettuces?)\b)"#, "_$1"),
        (#"\b((?:haricots?|feves?)\s+)beurres?\b"#, "$1_"),
        (#"\bbeurres?(\s+(?:bosc|hardy|d'anjou)\b)"#, "_$1"),
        (#"\b(franche[\s-]+)comte\b"#, "$1_"),
        (#"\bcustard(\s+(?:apples?|squash|marrow)\b)"#, "_$1"),
        (#"\bfromages?(\s+de\s+tetes?\b)"#, "_$1"),
        (#"\b(tetes?\s+)fromagees?\b"#, "$1_"),
        (#"\b(head\s+)cheeses?\b"#, "$1_"),
        (#"\b((?:bean|soy|soya|tofu)\s+)curds?\b"#, "$1_"),
        (#"\bkefir(\s+(?:d'eau|de\s+fruits?)\b)"#, "_$1"),
        (#"\b(water\s+)kefir\b"#, "$1_"),

        // Nuts
        (#"\bnoix(\s+(?:de\s+(?:coco|muscade|kola|cola|karite|palme|palmiste|veau|boeuf|jambon|ginkgo|lotus|lavage"#
            + #"|(?:saint|st)[\s-]jacques|petoncles?)|tigrees?)\b)"#, "_$1"),
        (#"\b((?:kola|cola|shea|palm|tiger|ginkgo|lotus|fox|soy|corn)\s+)nuts?\b(?!\s+(?:butter|milk))"#, "$1_"),

        // Wheat, oats, gluten
        (#"\bbles?(\s+(?:d'inde|noirs?|sarrasin)\b)"#, "_$1"),
        (#"\b(?:semoule|couscous|chapelure|boulgour)s?(\s+de\s+(?:"# + otherGrains + #")\b)"#, "_$1"),
        (#"\b((?:"# + otherGrainsEN + #")\s+)(?:semolina|couscous|breadcrumbs?)\b"#, "$1_"),
        (#"\b(sucre\s+)semoule\b"#, "$1_"),
        (#"\bgruau(\s+de\s+(?:ble|sarrasin|mais|riz|seigle)\b)"#, "_$1"),
        (#"\bbieres?(\s+(?:d'epinette|de\s+gingembre|de\s+racinette)\b)"#, "_$1"),
        (#"\b((?:root|ginger|spruce|birch)\s+)beers?\b"#, "$1_"),

        // Fish and shellfish
        (#"\bcaviars?(\s+(?:de\s+|d')(?:"# + vegetables + #")\b)"#, "_$1"),
        (#"\b((?:eggplant|aubergine|tomato|zucchini|squash|seaweed|mushroom|cowboy|texas)\s+)caviars?\b"#, "$1_"),
        (#"\b(groseilles?\s+a\s+)maquereaux?\b"#, "$1_"),
        (#"\b((?:prairie|rocky\s+mountain|vegetable)\s+)oysters?\b"#, "$1_"),
        (#"\boysters?(\s+(?:mushrooms?|plants?|crackers?)\b)"#, "_$1"),
        (#"\b(pleurotes?\s+(?:en\s+)?)huitres?\b"#, "$1_"),
        (#"\broe(\s+deers?\b)"#, "_$1"),
        (#"\btourteaux?(\s+(?:de\s+(?:soja|soya|tournesol|colza|lin)|fromagers?)\b)"#, "_$1"),
        (#"\bcrab(\s+apples?\b)"#, "_$1"),
    ]
}()

/// Works on normalized text.
func neutralizeCompounds(_ text: String) -> String {
    misleadingCompounds.reduce(text) { replace($1.pattern, in: $0, with: $1.template) }
}

// MARK: - Detection

/// Remove other foods whose name contains one of the entry's terms ("pomme cannelle" for "pomme").
private func removeOtherFoods(_ text: String, for entry: String) -> String {
    guard AllergenCatalog.family(for: entry) == nil else { return text }
    return (FoodNames.entry(for: entry)?.otherFoods ?? [])
        .compactMap(termPattern)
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

/// True if an Open Food Facts tag ("en:sesame-seeds") matches this profile entry.
/// - Parameter includeParent: for a single food ("amande"), also match its broader family ("nuts").
func tagMatches(_ tag: String, entry: String, profile: Profile, includeParent: Bool = false) -> Bool {
    let name = normalizeText(tag)
        .replacingOccurrences(of: #"^[a-z]{2}:"#, with: "", options: .regularExpression)
        .replacingOccurrences(of: "-", with: " ")
    var terms = profile.searchTerms(for: entry)
    if includeParent { terms += AllergenCatalog.parentLabelTerms(for: entry) }
    return terms.contains { containsTerm($0, in: name) }
}

/// Where the terms of an entry are in a text, to highlight them.
/// Skips the names that detection ignores ("pommes de terre" for "pomme").
func termRanges(for entry: String, profile: Profile, in text: String) -> [Range<String.Index>] {
    // Normalized copy, with the original position of each of its characters
    var normalized = ""
    var positions: [Range<String.Index>] = []
    for index in text.indices {
        let piece = normalizeText(String(text[index]))
        normalized += piece
        positions += Array(repeating: index..<text.index(after: index), count: piece.count)
    }

    func offsets(_ pattern: String) -> [Range<Int>] {
        var found: [Range<Int>] = []
        var start = normalized.startIndex
        while start < normalized.endIndex,
              let range = normalized.range(of: pattern, options: .regularExpression, range: start..<normalized.endIndex),
              !range.isEmpty {
            found.append(normalized.distance(from: normalized.startIndex, to: range.lowerBound)
                ..< normalized.distance(from: normalized.startIndex, to: range.upperBound))
            start = range.upperBound
        }
        return found
    }

    let otherFoods = AllergenCatalog.family(for: entry) == nil ? FoodNames.entry(for: entry)?.otherFoods ?? [] : []
    let ignored = otherFoods.compactMap(termPattern).flatMap(offsets)
    let compounds = misleadingCompounds.flatMap { offsets($0.pattern) }
    let characters = Array(normalized)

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

    var found = (ranges(profile.baseSearchTerms(for: entry), filtered: true)
        + ranges(profile.customTerms(for: entry), filtered: false))
        .filter { $0.upperBound <= positions.count }
        .map { positions[$0.lowerBound].lowerBound..<positions[$0.upperBound - 1].upperBound }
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

/// Run detection across all profiles. Returns only profiles with at least one detection.
func detectAllProfiles(_ profiles: [Profile], ingredientsText: String?, allergenTags: [String]?) -> [DetectionResult] {
    let text = ingredientsText ?? ""
    let tags = allergenTags ?? []
    // Without ingredients, the tags are all we have: stay on the safe side.
    let noIngredients = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

    return profiles.compactMap { profile in
        func detected(_ entries: [String]) -> [String] {
            entries.filter { entry in
                ingredientsContain(entry, profile: profile, text: text)
                    || tags.contains { tagMatches($0, entry: entry, profile: profile, includeParent: noIngredients) }
            }
        }
        let allergies = detected(profile.allergies)
        let intolerances = detected(profile.intolerances)
        guard !allergies.isEmpty || !intolerances.isEmpty else { return nil }
        return DetectionResult(
            profileName: profile.name,
            detectedAllergies: allergies,
            detectedIntolerances: intolerances
        )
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
    let found = aiDetected.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }

    return profiles.compactMap { profile in
        // Two profiles may share a name: the entries must match too
        var result = keywordResults.first {
            $0.profileName == profile.name
                && Set($0.detectedAllergies).isSubset(of: profile.allergies)
                && Set($0.detectedIntolerances).isSubset(of: profile.intolerances)
        }
            ?? DetectionResult(profileName: profile.name, detectedAllergies: [], detectedIntolerances: [])
        func added(_ entries: [String], _ caught: [String]) -> [String] {
            entries.filter { entry in
                !caught.contains(entry) && found.contains { isSameEntry($0, entry) }
                    && textConfirms(entry, profile: profile, text: ingredientsText)
            }
        }
        result.aiOnlyAllergies = added(profile.allergies, result.detectedAllergies)
        result.aiOnlyIntolerances = added(profile.intolerances, result.detectedIntolerances)
        return result.hasDetections ? result : nil
    }
}
