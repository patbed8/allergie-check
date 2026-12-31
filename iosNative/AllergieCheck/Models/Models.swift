// Models.swift — Data models for Allergie Check

import Foundation

// MARK: - Profile

struct Profile: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var allergies: [String]
    var intolerances: [String]
    /// Names added by the user, by normalized entry.
    var customTerms: [String: [String]] = [:]
    /// Verified names the user does not want, by normalized entry.
    var removedTerms: [String: [String]] = [:]
    /// Warn about "may contain" statements.
    var alertTraces = true

    static func makeId() -> String {
        UUID().uuidString
    }

    var itemCount: Int {
        allergies.count + intolerances.count
    }

    enum TermSource {
        /// Priority allergen: the list is fixed and its names cannot be removed.
        case catalog
        /// Food found in the verified base.
        case foodNames
        /// Unknown word: only the word itself and the user's own names are searched.
        case none
    }

    func source(for entry: String) -> TermSource {
        if AllergenCatalog.family(for: entry) != nil { return .catalog }
        return FoodNames.entry(for: entry) != nil ? .foodNames : .none
    }

    /// Verified names for an entry, without those the user removed.
    func verifiedTerms(for entry: String) -> [String] {
        if let fixed = AllergenCatalog.labelTerms(for: entry) { return fixed }
        guard let food = FoodNames.entry(for: entry) else { return [] }
        let removed = Set(removedTerms(for: entry).map(AllergenCatalog.normalize))
        return food.labelTerms.filter { !removed.contains(AllergenCatalog.normalize($0)) }
    }

    func customTerms(for entry: String) -> [String] {
        customTerms[AllergenCatalog.normalize(entry)] ?? []
    }

    func removedTerms(for entry: String) -> [String] {
        removedTerms[AllergenCatalog.normalize(entry)] ?? []
    }

    /// Verified terms to look for. The entry itself is added, except for a food of the base:
    /// its terms already cover it, and a word such as "thé" would match the English "the".
    func baseSearchTerms(for entry: String) -> [String] {
        let verified = verifiedTerms(for: entry)
        return source(for: entry) == .foodNames && !verified.isEmpty ? verified : [entry] + verified
    }

    /// All the terms to look for on a label.
    func searchTerms(for entry: String) -> [String] {
        (baseSearchTerms(for: entry) + customTerms(for: entry)).map { $0.lowercased() }
    }

    /// The last verified name cannot be removed: the entry would no longer detect anything.
    func canRemove(_ term: String, from entry: String) -> Bool {
        source(for: entry) == .foodNames && verifiedTerms(for: entry).count > 1
            && AllergenCatalog.normalize(term) != AllergenCatalog.normalize(entry)
    }

    mutating func addTerm(_ term: String, to entry: String) {
        let key = AllergenCatalog.normalize(entry)
        let name = term.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalized = AllergenCatalog.normalize(name)
        guard normalized.count > 1 else { return }
        // Adding back a removed verified name restores it
        if removedTerms(for: entry).contains(where: { AllergenCatalog.normalize($0) == normalized }) {
            restoreTerm(name, to: entry)
            return
        }
        guard !searchTerms(for: entry).contains(where: { AllergenCatalog.normalize($0) == normalized }) else { return }
        customTerms[key, default: []].append(name)
    }

    mutating func removeTerm(_ term: String, from entry: String) {
        let key = AllergenCatalog.normalize(entry)
        if customTerms(for: entry).contains(term) {
            customTerms[key]?.removeAll { $0 == term }
            if customTerms[key]?.isEmpty == true { customTerms[key] = nil }
        } else if canRemove(term, from: entry) {
            removedTerms[key, default: []].append(term)
        }
    }

    mutating func restoreTerm(_ term: String, to entry: String) {
        let key = AllergenCatalog.normalize(entry)
        let normalized = AllergenCatalog.normalize(term)
        removedTerms[key]?.removeAll { AllergenCatalog.normalize($0) == normalized }
        if removedTerms[key]?.isEmpty == true { removedTerms[key] = nil }
    }

    /// Forget the user's changes for an entry that is no longer in the profile.
    mutating func forgetTerms(of entry: String) {
        let key = AllergenCatalog.normalize(entry)
        guard !(allergies + intolerances).contains(where: { AllergenCatalog.normalize($0) == key }) else { return }
        customTerms[key] = nil
        removedTerms[key] = nil
    }
}

extension Profile {
    /// Profiles saved by older versions do not have the last three keys. Without this, decoding
    /// them would fail and the user's profiles would be replaced by an empty one.
    /// Their "synonyms" key held unverified AI names: it is ignored, then dropped at the next save.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        allergies = try container.decode([String].self, forKey: .allergies)
        intolerances = try container.decode([String].self, forKey: .intolerances)
        customTerms = try container.decodeIfPresent([String: [String]].self, forKey: .customTerms) ?? [:]
        removedTerms = try container.decodeIfPresent([String: [String]].self, forKey: .removedTerms) ?? [:]
        alertTraces = try container.decodeIfPresent(Bool.self, forKey: .alertTraces) ?? true
    }
}

// MARK: - Open Food Facts API

struct OFFResponse: Codable {
    let status: Int
    let product: OFFProduct?
}

struct OFFProduct: Codable, Equatable {
    let productName: String?
    let productNameFr: String?
    let ingredientsText: String?
    let allergensTags: [String]?
    /// "May contain" statements entered in Open Food Facts. Missing from older saved scans.
    var tracesTags: [String]? = nil

    enum CodingKeys: String, CodingKey {
        case productName = "product_name"
        case productNameFr = "product_name_fr"
        case ingredientsText = "ingredients_text"
        case allergensTags = "allergens_tags"
        case tracesTags = "traces_tags"
    }

    /// Open Food Facts often sends an empty French name.
    var displayName: String {
        [productNameFr, productName]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
    }
}

// MARK: - Scan Result (history)

struct ScanResult: Identifiable, Codable, Equatable {
    let id: String
    let barcode: String
    let productName: String
    let source: ScanSource
    let scannedAt: Date
    let productData: OFFProduct?
    /// What the AI answered for this product, so that the history shows the same result as the scan.
    /// Missing from older saved scans.
    var aiFound: [String]? = nil

    enum ScanSource: String, Codable {
        case barcode, ocr
    }
}

// MARK: - Detection Result

struct DetectionResult: Identifiable, Equatable {
    var id: String { profileId.isEmpty ? profileName : profileId }
    var profileId = ""
    let profileName: String
    let detectedAllergies: [String]
    let detectedIntolerances: [String]
    var aiOnlyAllergies: [String] = []
    var aiOnlyIntolerances: [String] = []
    /// Entries named only in a "may contain" statement.
    var traceAllergies: [String] = []
    var traceIntolerances: [String] = []

    /// Entries that are in the ingredients or declared as allergens.
    var contained: [String] {
        detectedAllergies + aiOnlyAllergies + detectedIntolerances + aiOnlyIntolerances
    }

    var traces: [String] { traceAllergies + traceIntolerances }

    var hasDetections: Bool { !contained.isEmpty || !traces.isEmpty }
}
