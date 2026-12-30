import XCTest
@testable import AllergieCheck

final class AllergenDetectionTests: XCTestCase {

    private func detects(_ entry: String, _ ingredients: String?, tags: [String] = [],
                         adding: [String] = []) -> Bool {
        var profile = Profile(id: "1", name: "Test", allergies: [entry], intolerances: [])
        adding.forEach { profile.addTerm($0, to: entry) }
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

    func testUnknownWordsUseOnlyTheNamesTheUserAdds() {
        XCTAssertTrue(detects("codéine", "codéine"))
        XCTAssertFalse(detects("codéine", "méthylmorphine"))
        XCTAssertTrue(detects("codéine", "méthylmorphine", adding: ["Méthylmorphine "]))
        XCTAssertFalse(detects("codéine", "thon, eau, sel", tags: ["en:fish"]))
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
        XCTAssertEqual(try JSONDecoder().decode([Profile].self, from: JSONEncoder().encode(profiles)), profiles)
    }

    // MARK: - "May contain"

    private enum Level { case none, traces, contains }

    private func level(_ entry: String, _ ingredients: String?, traces: [String] = [], alert: Bool = true) -> Level {
        var profile = Profile(id: "1", name: "Test", allergies: [entry], intolerances: [])
        profile.alertTraces = alert
        guard let result = detectAllProfiles([profile], ingredientsText: ingredients, allergenTags: nil, tracesTags: traces).first
        else { return .none }
        return result.contained.isEmpty ? .traces : .contains
    }

    func testMayContainIsSeparateFromIngredients() {
        for (entry, text) in [
            ("arachides", "Farine, sucre. Peut contenir : arachides, noix."),
            ("noix", "Farine, sucre. Peut contenir : arachides, noix."),
            ("arachides", "flour, sugar. May contain peanuts and milk."),
            ("arachides", "Farine, sel. Peut contenir des traces d'arachides, de noix et de lait"),
            ("lait", "Farine, sel, peut contenir des traces d'arachides, de noix et de lait"),
            ("lait", "chocolat noir (peut contenir du lait), sucre"),
            ("soya", "Farine, sel. Fabriqué dans une usine qui utilise du soya."),
            ("arachides", "Oats, salt. Made in a facility that also processes peanuts."),
            ("arachides", "Sucre. PEUT CONTENIR / MAY CONTAIN: ARACHIDES/PEANUTS"),
            ("amande", "Farine. Peut contenir des noix."),
            ("lait", "Farine. Peut contenir : arachides,\nlait"),
        ] { XCTAssertEqual(level(entry, text), .traces, "\(entry): \(text)") }
    }

    func testAnIngredientStaysTheStrongerAlert() {
        for (entry, text) in [
            ("lait", "Farine, lait. Peut contenir du lait."),
            ("lait", "Peut contenir des noix. Ingrédients : farine, lait"),
            ("lait", "Peut contenir des noix INGREDIENTS: flour, milk"),
            ("lait", "sucre, peut contenir des noix, lait"),
            ("lait", "chocolat (peut contenir des noix), lait"),
            ("lait", "Farine. Peut contenir des noix. Contient : lait"),
            ("arachides", "Made in Canada with roasted peanuts, salt"),
            ("lait", "Peut contenir des noix\nlait, sucre"),
        ] { XCTAssertEqual(level(entry, text), .contains, "\(entry): \(text)") }
    }

    func testMayContainDoesNotAlertForNothing() {
        for (entry, text) in [
            ("arachides", "Farine. Peut contenir du lait."),
            ("amande", "Flour. May contain walnuts."),
            ("noix", "Farine. Peut contenir de la noix de coco."),
            ("noix", "Farine, sans traces de noix"),
        ] { XCTAssertEqual(level(entry, text), .none, "\(entry): \(text)") }
    }

    func testTraceTags() {
        XCTAssertEqual(level("arachides", "farine", traces: ["en:peanuts"]), .traces)
        XCTAssertEqual(level("amande", "farine", traces: ["en:nuts"]), .traces)
        XCTAssertEqual(level("lait", "farine", traces: ["en:nuts"]), .none)
        XCTAssertEqual(level("lait", "farine, lait", traces: ["en:milk"]), .contains)
    }

    func testTracesCanBeTurnedOff() {
        XCTAssertEqual(level("lait", "Farine. Peut contenir du lait.", traces: ["en:milk"], alert: false), .none)
        XCTAssertEqual(level("lait", "Farine, lait.", alert: false), .contains)
    }

    func testProfilesSavedBeforeTracesStillLoad() throws {
        let old = #"{"id":"1","name":"A","allergies":["lait"],"intolerances":[]}"#
        XCTAssertTrue(try JSONDecoder().decode(Profile.self, from: Data(old.utf8)).alertTraces)
        let scan = #"{"product_name":"A","ingredients_text":"lait","allergens_tags":[]}"#
        XCTAssertNil(try JSONDecoder().decode(OFFProduct.self, from: Data(scan.utf8)).tracesTags)
        let new = #"{"product_name":"A","traces_tags":["en:nuts"]}"#
        XCTAssertEqual(try JSONDecoder().decode(OFFProduct.self, from: Data(new.utf8)).tracesTags, ["en:nuts"])
    }

    func testAIDoesNotTurnTracesIntoIngredients() {
        let text = "Farine. Peut contenir du lait."
        let profiles = [Profile(id: "1", name: "Test", allergies: ["lait"], intolerances: [])]
        let keywords = detectAllProfiles(profiles, ingredientsText: text, allergenTags: nil)
        let merged = mergeWithAIFindings(keywordResults: keywords, aiDetected: ["lait"], profiles: profiles, ingredientsText: text)
        XCTAssertEqual(merged.first?.traceAllergies, ["lait"])
        XCTAssertEqual(merged.first?.contained, [])
    }

    func testEvidenceWords() {
        func words(_ entry: String, _ text: String) -> [[String]] {
            let found = evidence(for: entry, profile: Profile(id: "1", name: "T", allergies: [entry], intolerances: []), in: text)
            return [evidenceWords(found.contained, in: text), evidenceWords(found.traces, in: text)]
        }
        XCTAssertEqual(words("lait", "Farine, Beurre, caséinate de sodium, beurre. Peut contenir du lait."),
                       [["beurre", "caséinate"], ["lait"]])
        XCTAssertEqual(words("noix", "Sans noix, amandes"), [["amandes"], []])
        XCTAssertEqual(words("amande", "Farine. Peut contenir des noix."), [[], ["noix"]])
    }

    func testStatementsAreKeptFromAPhoto() {
        let label = "Biscuits Ingrédients: farine, sucre. Peut contenir des arachides. Valeur nutritive"
        XCTAssertEqual(addingTraceStatements(to: "farine, sucre", from: label), "farine, sucre\nPeut contenir des arachides.")
        XCTAssertEqual(addingTraceStatements(to: label, from: label), label)
        XCTAssertFalse(hasIngredients("Peut contenir des noix."))
        XCTAssertFalse(hasIngredients(nil))
        XCTAssertTrue(hasIngredients("sel"))
    }
}
