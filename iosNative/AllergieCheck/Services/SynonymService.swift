// SynonymService.swift — Name suggestions for unknown words: PCC (iOS 27+) → on-device (iOS 26+) → none

import Foundation

#if canImport(FoundationModels)
import FoundationModels
#endif

// PCC stays compiled out until Apple grants com.apple.developer.private-cloud-compute.
// Without that entitlement, using the PCC model stops the app with a fatal error that
// cannot be caught, even though its availability reads .available.
// Once granted: add the entitlement, then PCC_ENABLED to SWIFT_ACTIVE_COMPILATION_CONDITIONS.

enum SynonymService {

    /// True if at least one AI tier can generate synonyms right now.
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        #if PCC_ENABLED
        if #available(iOS 27, *) {
            let pcc = PrivateCloudComputeLanguageModel()
            if case .available = pcc.availability { return true }
        }
        #endif
        if #available(iOS 26, *) {
            return SystemLanguageModel.default.isAvailable
        }
        #endif
        return false
    }

    /// Suggests FR+EN names for a word that is not in the verified base.
    /// The model can be wrong: nothing is searched until the user approves a name.
    ///
    /// Fallback hierarchy:
    ///   1. PrivateCloudComputeLanguageModel (iOS 27+) — guided generation + light reasoning
    ///   2. SystemLanguageModel on-device (iOS 26+) — text response + JSON parsing
    ///   3. Returns [] — the user can still add names by hand
    ///
    /// Network failures, quota limits, and parsing errors are all caught silently.
    static func generateSynonyms(for term: String) async -> [String] {
        #if canImport(FoundationModels)
        #if PCC_ENABLED
        if #available(iOS 27, *) {
            let pcc = PrivateCloudComputeLanguageModel()
            if case .available = pcc.availability {
                let session = LanguageModelSession(model: pcc, instructions: pccInstructionsText)
                if let result = await runPCC(session, term: term) {
                    return result
                }
                // PCC failed (network, quota, etc.) — fall through to on-device
            }
        }
        #endif
        if #available(iOS 26, *) {
            if SystemLanguageModel.default.isAvailable {
                let session = LanguageModelSession(instructions: onDeviceInstructionsText)
                if let result = await runOnDevice(session, term: term) {
                    return result
                }
            }
        }
        #endif
        return []
    }

    // MARK: - Private

    // PCC: guided generation handles format — no JSON instruction needed
    private static let pccInstructionsText = """
        You are a food allergen expert. For any ingredient or substance given, list synonyms, \
        scientific names, derivatives, and related ingredients that could appear on a food label \
        in French or English. Include common names, scientific names, and derived ingredients. \
        Do NOT include the original term itself.
        """

    // On-device: text response — model must output JSON so we can parse it
    private static let onDeviceInstructionsText = """
        You are a food labelling expert. Given one food or substance, list the other names \
        of that SAME food or substance on a food label, in French and in English: \
        translation, scientific name, ingredients made from it. \
        Never list a different food, even if its name looks similar. \
        List at most 8 names. If you are not sure, reply []. \
        Do NOT include the original term itself. \
        Reply ONLY with a valid JSON array of strings. No explanation, no markdown.
        """

    private static func parseJSON(_ text: String, excluding term: String) -> [String]? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Strip markdown code fences if present
        if s.hasPrefix("```") {
            if let nl = s.firstIndex(of: "\n") { s = String(s[s.index(after: nl)...]) }
            if let fence = s.range(of: "```", options: .backwards) { s = String(s[..<fence.lowerBound]) }
            s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let data = s.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data) as? [String]
        else { return nil }
        let lower = term.lowercased()
        let filtered = parsed.map { $0.lowercased() }.filter { !$0.isEmpty && $0 != lower }
        return filtered.isEmpty ? nil : filtered
    }

    #if canImport(FoundationModels)
    #if PCC_ENABLED
    /// PCC guided generation with light reasoning — iOS 27+ only (ContextOptions requires iOS 27+).
    @available(iOS 27, *)
    private static func runPCC(_ session: LanguageModelSession, term: String) async -> [String]? {
        do {
            let response = try await session.respond(
                to: "Term: \(term)",
                generating: [String].self,
                options: GenerationOptions(),
                contextOptions: ContextOptions(reasoningLevel: .light)
            )
            let lower = term.lowercased()
            let filtered = response.content
                .map { $0.lowercased() }
                .filter { !$0.isEmpty && $0 != lower }
            return filtered.isEmpty ? nil : filtered
        } catch {
            return nil
        }
    }
    #endif

    /// On-device text response + JSON parsing — the proven approach for iOS 26.
    @available(iOS 26, *)
    private static func runOnDevice(_ session: LanguageModelSession, term: String) async -> [String]? {
        do {
            let response = try await session.respond(to: "Term: \(term)")
            return parseJSON(response.content, excluding: term)
        } catch {
            return nil
        }
    }
    #endif
}
