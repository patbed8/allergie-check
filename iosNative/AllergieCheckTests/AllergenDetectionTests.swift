import XCTest
@testable import AllergieCheck

final class AllergenDetectionTests: XCTestCase {

    private func detects(_ entry: String, _ ingredients: String?, tags: [String] = [],
                         synonyms: [String: [String]] = [:]) -> Bool {
        let profile = Profile(id: "1", name: "Test", allergies: [entry], intolerances: [], synonyms: synonyms)
        return !detectAllProfiles([profile], ingredientsText: ingredients, allergenTags: tags).isEmpty
    }

    private func assertDetected(_ cases: [(String, String)], line: UInt = #line) {
        for (entry, text) in cases { XCTAssertTrue(detects(entry, text), "\(entry) missed in: \(text)", line: line) }
    }

    private func assertClear(_ cases: [(String, String)], line: UInt = #line) {
        for (entry, text) in cases { XCTAssertFalse(detects(entry, text), "\(entry) wrongly found in: \(text)", line: line) }
    }

    /// v0.7 deleted the whole ingredient as soon as it contained "sans" or "free".
    func testPartialClaimsDoNotHideAnAllergen() {
        assertDetected([
            ("lait", "Sucre, lait sans lactose, cacao"),
            ("lait", "sugar, lactose-free milk, cocoa"),
            ("lait", "sugar, fat-free milk powder, salt"),
            ("lait", "poudre de lait sans gras"),
            ("lait", "SANS GLUTEN Ingrédients: poudre de lait, sel"),
            ("oeufs", "sugar, free-range eggs"),
            ("blé", "farine de blé sans gluten"),
            ("arachides", "sans noix, arachides"),
        ])
    }

    func testFreeOfClaimsAreRespected() {
        assertClear([
            ("gluten", "avoine sans gluten, sucre"),
            ("gluten", "gluten-free oats, sugar"),
            ("gluten", "sans gluten"),
            ("blé", "farine de riz sans gluten"),
            ("lactose", "lait sans lactose"),
            ("lait", "sans produits laitiers"),
            ("noix", "sans arachides ni noix"),
            ("arachides", "peanut-free"),
        ])
        assertDetected([("gluten", "avoine sans gluten, farine de blé")])
    }

    func testBilingualLabelsAndPunctuation() {
        assertDetected([
            ("lait", "LAIT/MILK, SUCRE/SUGAR"),
            ("blé", "wheat/blé"),
            ("sulfites", "vinegar [sulphites]"),
            ("soya", "lécithine (soya*)"),
            ("oeufs", "ŒUFS ENTIERS"),
            ("lait", "Ingrédients:lait"),
            ("noix", "noix de\ncajou"),
        ])
    }

    func testMisleadingFoodNames() {
        assertClear([
            ("lait", "beurre de cacao, cocoa butter, lait de coco, coconut milk"),
            ("lait", "beurre d'arachide, lait de soya, almond milk"),
            ("lait", "crème de tartre, cream of tartar"),
            ("noix", "noix de coco, noix de muscade"),
            ("noix", "peanuts, nutmeg, coconut"),
            ("pomme", "pommes de terre, pommes de ierre"),
            ("blé", "blé d'Inde, blé noir"),
            ("poisson", "codéine"),
        ])
        assertDetected([
            ("arachides", "beurre d'arachide"),
            ("soya", "lait de soya"),
            ("amande", "almond milk"),
            ("noix de coco", "noix de coco râpée"),
            ("lait", "almond milk chocolate"),
            ("lait", "beurre, lait de coco"),
            ("pomme", "pommes de terre, pomme"),
        ])
    }

    func testTermsOutsideTheCatalogUseSavedSynonyms() {
        XCTAssertFalse(detects("pomme", "apple and/or grape juice"))
        XCTAssertTrue(detects("pomme", "apple and/or grape juice", synonyms: ["pomme": ["apple"]]))
        XCTAssertTrue(detects("codéine", "codéine"))
        XCTAssertFalse(detects("codéine", "thon, eau, sel", tags: ["en:fish"]))
    }

    func testCatalogWinsOverSavedSynonyms() {
        XCTAssertFalse(detects("lait", "sucre, sel", synonyms: ["lait": ["sucre"]]))
    }

    func testOpenFoodFactsTags() {
        XCTAssertTrue(detects("lait", nil, tags: ["en:milk"]))
        XCTAssertTrue(detects("sésame", nil, tags: ["en:sesame-seeds"]))
        XCTAssertTrue(detects("sulfites", nil, tags: ["en:sulphur-dioxide-and-sulphites"]))
        XCTAssertTrue(detects("soya", nil, tags: ["en:soybeans"]))
        XCTAssertFalse(detects("noix", nil, tags: ["en:peanuts"]))
        // A single food also reacts to its family when the ingredients are unknown
        XCTAssertTrue(detects("amande", nil, tags: ["en:nuts"]))
        XCTAssertFalse(detects("amande", "noix de cajou", tags: ["en:nuts"]))
    }

    /// Profiles saved by v0.7 have no "synonyms" key and must survive the update.
    func testProfilesFromOlderVersionsAreKept() throws {
        let saved = #"[{"id":"abc","name":"Moi","allergies":["arachides"],"intolerances":["lactose"]}]"#
        let profiles = try JSONDecoder().decode([Profile].self, from: Data(saved.utf8))
        XCTAssertEqual(profiles.first?.allergies, ["arachides"])
        XCTAssertEqual(profiles.first?.synonyms, [:])
        XCTAssertEqual(try JSONDecoder().decode([Profile].self, from: JSONEncoder().encode(profiles)), profiles)
    }

    func testOnlyUnknownTermsNeedAI() {
        let profile = Profile(id: "1", name: "Test", allergies: [], intolerances: [])
        XCTAssertFalse(profile.needsSynonyms(for: "arachides"))
        XCTAssertTrue(profile.needsSynonyms(for: "pomme"))
    }
}
