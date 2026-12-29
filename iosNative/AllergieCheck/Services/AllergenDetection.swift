// AllergenDetection.swift — Profile-based allergen detection using dynamic synonyms

import Foundation

// MARK: - Accent normalization

/// Strip accents to normalize French text (e.g. "epeautre" -> "epeautre")
func stripAccents(_ str: String) -> String {
    str.folding(options: .diacriticInsensitive, locale: .current)
}

// MARK: - Free-of claim removal

/// Remove entire ingredient segments that contain "sans X", "X-free", or "free of X".
/// Splits by comma and drops any segment that matches a free-of pattern.
func removeFreeOfClaims(_ text: String) -> String {
    let segments = text.components(separatedBy: ",")
    let filtered = segments.filter { segment in
        let s = segment.trimmingCharacters(in: .whitespaces).lowercased()
        if s.range(of: #"\bsans\s+\w+"#, options: .regularExpression) != nil { return false }
        if s.range(of: #"\w+[-\s]free\b"#, options: .regularExpression) != nil { return false }
        if s.range(of: #"\bfree\s+of\s+\w+"#, options: .regularExpression) != nil { return false }
        return true
    }
    return filtered.joined(separator: ",")
}

// MARK: - Word-boundary keyword matching

/// Check if keyword appears as a whole word (not as substring of another word).
/// Multi-word keywords (e.g. "noix du bresil") use simple contains since they're specific enough.
func keywordInText(_ kw: String, text: String) -> Bool {
    if kw.contains(" ") {
        return text.contains(kw) || text.contains(stripAccents(kw))
    }
    let escaped = NSRegularExpression.escapedPattern(for: kw)
    let pattern = #"(?:^|[\s,;:()])"# + escaped + #"(?:s|es)?(?=[\s,;:().]|$)"#
    if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
        let range = NSRange(text.startIndex..., in: text)
        if regex.firstMatch(in: text, range: range) != nil { return true }
        let stripped = stripAccents(text)
        let strippedRange = NSRange(stripped.startIndex..., in: stripped)
        if regex.firstMatch(in: stripped, range: strippedRange) != nil { return true }
    }
    return false
}

// MARK: - Compound phrase neutralization

/// Regex patterns for multi-word food terms that contain allergen keywords but are NOT allergens.
private let safeCompoundPatterns: [(pattern: String, token: String)] = [
    (#"\bpommes?\s+de\s+\S*erres?\b"#, "_POTATO_"),
    (#"\bpotatoe?s?\b"#, "_POTATO_"),
    (#"\bbeurre\s+de\s+cacao\b"#, "_COCOA_BUTTER_"),
    (#"\bcocoa\s+butter\b"#, "_COCOA_BUTTER_"),
    (#"\bbeurre\s+de\s+karit\w*\b"#, "_SHEA_BUTTER_"),
    (#"\bshea\s+butter\b"#, "_SHEA_BUTTER_"),
    (#"\bcr[eè]me\s+de\s+cacao\b"#, "_COCOA_CREAM_"),
    (#"\blait\s+de\s+coco\b"#, "_COCONUT_MILK_"),
    (#"\bcoconut\s+milk\b"#, "_COCONUT_MILK_"),
    (#"\bcr[eè]me\s+de\s+coco\b"#, "_COCONUT_CREAM_"),
    (#"\bcoconut\s+cream\b"#, "_COCONUT_CREAM_"),
]

/// Replace known safe compound phrases with neutral tokens to prevent false positives.
func neutralizeCompounds(_ text: String) -> String {
    var result = text
    for (pattern, token) in safeCompoundPatterns {
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
            result = regex.stringByReplacingMatches(
                in: result, range: NSRange(result.startIndex..., in: result), withTemplate: token)
        }
    }
    return result
}

// MARK: - Detection using profile synonyms

/// Detect which allergens from the list appear in the text or tags, using profile synonyms.
func detectAllergens(_ list: [String], profile: Profile, text: String, tags: [String]) -> [String] {
    list.filter { allergen in
        let searchTerms = profile.searchTerms(for: allergen)
        let inIngredients = searchTerms.contains { kw in keywordInText(kw, text: text) }
        let inTags = tags.contains { tag in
            searchTerms.contains { kw in tag.contains(kw) || kw.contains(tag) }
        }
        return inIngredients || inTags
    }
}

/// Run detection across all profiles using each profile's saved synonyms.
/// Returns only profiles with at least one detection.
func detectAllProfiles(_ profiles: [Profile], ingredientsText: String?, allergenTags: [String]?) -> [DetectionResult] {
    let text = neutralizeCompounds(removeFreeOfClaims((ingredientsText ?? "").lowercased()))
    let tags = (allergenTags ?? []).map { $0.replacingOccurrences(of: #"^[a-z]{2}:"#, with: "", options: .regularExpression).lowercased() }

    return profiles.compactMap { profile in
        let allergies = detectAllergens(profile.allergies, profile: profile, text: text, tags: tags)
        let intolerances = detectAllergens(profile.intolerances, profile: profile, text: text, tags: tags)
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
