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
    let words = normalizeText(term)
        .split(whereSeparator: { $0.isWhitespace || $0 == "-" })
        .map { word -> String in
            let base = word.count > 3 && word.hasSuffix("s") ? String(word.dropLast()) : String(word)
            return NSRegularExpression.escapedPattern(for: base) + "(?:s|es)?"
        }
    guard !words.isEmpty else { return false }
    let pattern = "(?<![a-z0-9])" + words.joined(separator: #"[\s-]+"#) + "(?![a-z0-9])"
    return text.range(of: pattern, options: .regularExpression) != nil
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
    let plants = "arachides?|cacahuetes?|cacahouetes?|amandes?|cajou|noisettes?|pistaches?|noix|soya|soja|avoine|riz"
        + "|coco|cacao|karite|sesame|tournesol|chanvre|pois|pommes?"
    let plantsEN = "peanuts?|almonds?|cashews?|hazelnuts?|pistachios?|nut|soy|soya|oat|rice|coconut|cocoa|shea"
        + "|sesame|sunflower|hemp|pea|apple"
    return [
        // Also tolerates OCR typos such as "pommes de ierre"
        (#"\bpommes?(\s+de\s+\S*erres?\b)"#, "_$1"),
        (#"\b(?:beurre|lait|creme)(\s+(?:de\s+|d')(?:"# + plants + #")\b)"#, "_$1"),
        (#"\b((?:"# + plantsEN + #")\s+)(?:butter|milk|cream)\b(?!\s+(?:chocolate|powder|solids|cheese))"#, "$1_"),
        (#"\bcreme(\s+de\s+tartre\b)"#, "_$1"),
        (#"\bcream(\s+of\s+tartar\b)"#, "_$1"),
        (#"\bnoix(\s+de\s+(?:coco|muscade)\b)"#, "_$1"),
        // Corn and buckwheat
        (#"\bble(\s+(?:d'inde|noir|sarrasin)\b)"#, "_$1"),
        (#"\bsemoule(\s+de\s+(?:mais|riz)\b)"#, "_$1"),
    ]
}()

/// Works on normalized text.
func neutralizeCompounds(_ text: String) -> String {
    misleadingCompounds.reduce(text) { replace($1.pattern, in: $0, with: $1.template) }
}

// MARK: - Detection

/// True if the ingredients contain this profile entry or one of its related names.
func ingredientsContain(_ entry: String, profile: Profile, text: String) -> Bool {
    let cleaned = removeFreeOfClaims(normalizeText(text), for: entry)
    let neutralized = neutralizeCompounds(cleaned)
    return profile.searchTerms(for: entry).contains { term in
        // A name of several words ("noix de coco") is specific enough for the original text.
        containsTerm(term, in: term.contains(" ") ? cleaned : neutralized)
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

/// Merges keyword-detection results with AI-detected allergens.
/// AI findings already caught by keywords are skipped. New findings are added as aiOnly.
func mergeWithAIFindings(
    keywordResults: [DetectionResult],
    aiDetected: [String],
    profiles: [Profile]
) -> [DetectionResult] {
    var resultMap: [String: DetectionResult] = [:]
    for r in keywordResults {
        resultMap[r.profileName] = r
    }

    let lowerAI = aiDetected.map { $0.lowercased().trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }

    for profile in profiles {
        for aiAllergen in lowerAI {
            let inAllergies = profile.allergies.contains { a in
                let la = a.lowercased()
                return aiAllergen.contains(la) || la.contains(aiAllergen)
            }
            let inIntolerances = profile.intolerances.contains { i in
                let li = i.lowercased()
                return aiAllergen.contains(li) || li.contains(aiAllergen)
            }

            guard inAllergies || inIntolerances else { continue }

            if resultMap[profile.name] == nil {
                resultMap[profile.name] = DetectionResult(
                    profileName: profile.name,
                    detectedAllergies: [],
                    detectedIntolerances: []
                )
            }

            var entry = resultMap[profile.name]!
            let alreadyCaught = (entry.detectedAllergies + entry.detectedIntolerances).contains { kw in
                let lkw = kw.lowercased()
                return lkw.contains(aiAllergen) || aiAllergen.contains(lkw)
            }
            if alreadyCaught { continue }

            if inAllergies && !entry.aiOnlyAllergies.contains(aiAllergen) {
                entry.aiOnlyAllergies.append(aiAllergen)
            } else if inIntolerances && !entry.aiOnlyIntolerances.contains(aiAllergen) {
                entry.aiOnlyIntolerances.append(aiAllergen)
            }
            resultMap[profile.name] = entry
        }
    }

    return Array(resultMap.values).filter { $0.hasDetections }
}
