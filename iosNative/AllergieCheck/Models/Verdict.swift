// Verdict.swift — Overall answer for a product

import Foundation

/// The app never says that a product is safe: it only says what it found.
enum Verdict: Equatable {
    case contains([String])
    case mayContain([String])
    case nothing
    case noIngredients
    /// Nobody to check for: no profile has a food to avoid, or nobody is chosen.
    case noProfile

    init(results: [DetectionResult], hasProfiles: Bool, hasIngredients: Bool) {
        let contained = results.flatMap(\.contained).removingDuplicates()
        let traces = results.flatMap(\.traces).removingDuplicates().filter { !contained.contains($0) }
        if !hasProfiles {
            self = .noProfile
        } else if !contained.isEmpty {
            self = .contains(contained)
        } else if !traces.isEmpty {
            self = .mayContain(traces)
        } else {
            self = hasIngredients ? .nothing : .noIngredients
        }
    }

    init(scan: ScanResult, profiles: [Profile]) {
        guard let product = scan.productData else {
            self = profiles.isEmpty ? .noProfile : .noIngredients
            return
        }
        self.init(results: checkProduct(product, aiFound: scan.aiFound ?? [], profiles: profiles),
                  hasProfiles: !profiles.isEmpty,
                  hasIngredients: hasIngredients(product.ingredientsText))
    }
}

/// Checking a product takes a moment: the lists keep the answers until a profile changes.
@MainActor
final class VerdictCache {
    private var verdicts: [String: Verdict] = [:]
    private var profiles: [Profile] = []

    func verdict(for scan: ScanResult, profiles: [Profile]) -> Verdict {
        if profiles != self.profiles {
            self.profiles = profiles
            verdicts = [:]
        }
        if let known = verdicts[scan.id] { return known }
        let verdict = Verdict(scan: scan, profiles: profiles)
        verdicts[scan.id] = verdict
        return verdict
    }
}
