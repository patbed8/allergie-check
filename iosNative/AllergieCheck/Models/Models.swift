// Models.swift — Data models for Allergie Check

import Foundation

// MARK: - Profile

struct Profile: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var allergies: [String]
    var intolerances: [String]
    var synonyms: [String: [String]] = [:]

    static func makeId() -> String {
        UUID().uuidString
    }

    var itemCount: Int {
        allergies.count + intolerances.count
    }

    /// Related names for an entry: the fixed catalog first, then the AI-generated synonyms.
    func relatedTerms(for term: String) -> [String] {
        AllergenCatalog.labelTerms(for: term) ?? synonyms[term] ?? []
    }

    /// Returns all search terms for a given allergen/intolerance: the term itself + its related names.
    func searchTerms(for term: String) -> [String] {
        ([term] + relatedTerms(for: term)).map { $0.lowercased() }
    }

    /// True when the entry is not in the catalog and has no AI synonyms yet.
    func needsSynonyms(for term: String) -> Bool {
        relatedTerms(for: term).isEmpty
    }
}

extension Profile {
    /// Profiles saved before v0.8 have no "synonyms" key. Without this, decoding them would
    /// fail and the user's profiles would be replaced by an empty one.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        allergies = try container.decode([String].self, forKey: .allergies)
        intolerances = try container.decode([String].self, forKey: .intolerances)
        synonyms = try container.decodeIfPresent([String: [String]].self, forKey: .synonyms) ?? [:]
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

    enum CodingKeys: String, CodingKey {
        case productName = "product_name"
        case productNameFr = "product_name_fr"
        case ingredientsText = "ingredients_text"
        case allergensTags = "allergens_tags"
    }

    var displayName: String {
        productNameFr ?? productName ?? ""
    }
}

// MARK: - Scan Result (recent scans)

struct ScanResult: Identifiable, Codable {
    let id: String
    let barcode: String
    let productName: String
    let source: ScanSource
    let scannedAt: Date
    let productData: OFFProduct?

    enum ScanSource: String, Codable {
        case barcode, ocr
    }
}

// MARK: - Detection Result

struct DetectionResult: Identifiable, Equatable {
    var id: String { profileName }
    let profileName: String
    let detectedAllergies: [String]
    let detectedIntolerances: [String]
    var aiOnlyAllergies: [String] = []
    var aiOnlyIntolerances: [String] = []

    var hasDetections: Bool {
        !detectedAllergies.isEmpty || !detectedIntolerances.isEmpty ||
        !aiOnlyAllergies.isEmpty || !aiOnlyIntolerances.isEmpty
    }
}
