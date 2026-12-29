import XCTest
@testable import AllergieCheck

final class AllergenCatalogTests: XCTestCase {

    func testAliasesBelongToOneFamily() {
        var owner: [String: String] = [:]
        for family in AllergenCatalog.families {
            for alias in family.aliases {
                let key = AllergenCatalog.normalize(alias)
                XCTAssertTrue(owner[key] == nil || owner[key] == family.id, "\(alias) is in two families")
                owner[key] = family.id
            }
        }
    }

    func testLookupIgnoresCaseAccentsAndPlural() {
        for entry in ["Arachides", "ARACHIDE", "peanuts"] {
            XCTAssertEqual(AllergenCatalog.family(for: entry)?.id, "peanut", entry)
        }
        for entry in ["œufs", "Oeuf", "eggs"] {
            XCTAssertEqual(AllergenCatalog.family(for: entry)?.id, "egg", entry)
        }
        XCTAssertEqual(AllergenCatalog.family(for: " ble ")?.id, "wheat")
        XCTAssertEqual(AllergenCatalog.family(for: "Crustacés")?.id, "crustaceans")
    }

    /// v0.7 matched "codéine" to fish because it contains "cod".
    func testUnknownTermsAreNotMatchedBySubstring() {
        for entry in ["codéine", "pomme", "apple", "noix de coco", "muscade", "maïs", "sarrasin", ""] {
            XCTAssertNil(AllergenCatalog.labelTerms(for: entry), entry)
        }
    }

    func testSingleFoodDoesNotBringItsWholeFamily() {
        XCTAssertEqual(AllergenCatalog.family(for: "amandes")?.id, "almond")
        XCTAssertFalse(AllergenCatalog.labelTerms(for: "amandes")!.contains("cashew"))
        XCTAssertFalse(AllergenCatalog.labelTerms(for: "saumon")!.contains("thon"))
    }

    func testEachPriorityAllergenIsFoundInFrenchAndEnglish() {
        let samples: [(entry: String, labels: [String])] = [
            ("arachides", ["sucre, arachides, sel", "sugar, peanuts, salt"]),
            ("noix", ["sucre, noix de cajou", "sugar, walnuts", "avelines"]),
            ("lait", ["poudre de lait", "whey powder", "caséinate de sodium", "sodium caseinate"]),
            ("oeufs", ["blanc d'oeuf, œufs entiers", "egg whites", "ovalbumin"]),
            ("soya", ["lécithine de soya", "soy lecithin", "tofu"]),
            ("sésame", ["graines de sésame", "sesame seeds", "tahini"]),
            ("moutarde", ["graines de moutarde", "mustard seed"]),
            ("sulfites", ["métabisulfite de sodium", "sulphites", "e220"]),
            ("blé", ["farine de blé", "wheat flour", "triticale"]),
            ("gluten", ["orge", "barley malt", "seigle", "rye", "avoine", "oats", "blé", "wheat"]),
            ("poisson", ["thon", "tuna", "saumon", "cod"]),
            ("crustacés", ["crevettes", "shrimp", "homard", "crab"]),
            ("mollusques", ["huîtres", "oysters", "moules", "scallops"]),
        ]
        for (entry, labels) in samples {
            let terms = AllergenCatalog.labelTerms(for: entry) ?? []
            for label in labels {
                XCTAssertTrue(terms.contains { keywordInText($0, text: label) }, "\(entry) not found in: \(label)")
            }
        }
    }
}
