import XCTest
@testable import AllergieCheck

final class FoodNamesTests: XCTestCase {

    private func profile(_ entry: String) -> Profile {
        Profile(id: "1", name: "Test", allergies: [entry], intolerances: [])
    }

    private func detects(_ entry: String, _ text: String) -> Bool {
        ingredientsContain(entry, profile: profile(entry), text: text)
    }

    private func assertDetected(_ cases: [(String, String)], line: UInt = #line) {
        for (entry, text) in cases { XCTAssertTrue(detects(entry, text), "\(entry) missed in: \(text)", line: line) }
    }

    private func assertClear(_ cases: [(String, String)], line: UInt = #line) {
        for (entry, text) in cases { XCTAssertFalse(detects(entry, text), "\(entry) wrongly found in: \(text)", line: line) }
    }

    func testBaseIsBundled() {
        XCTAssertTrue(FoodNames.isLoaded)
    }

    /// The bug reported on 2026-12-29: different names for "pomme" and "pommes", and "potato" for both.
    func testAppleAndPotatoAreNotMixedUp() {
        let apple = profile("pomme").verifiedTerms(for: "pomme")
        XCTAssertTrue(apple.contains("apple"))
        XCTAssertFalse(apple.contains { $0.contains("potato") || $0.contains("terre") })
        for name in ["pommes", "Pomme", "POMMES ", "apple", "apples", "les pommes", "la pomme"] {
            XCTAssertEqual(profile(name).verifiedTerms(for: name), apple, name)
        }
        let potato = profile("pomme de terre").verifiedTerms(for: "pomme de terre")
        XCTAssertTrue(potato.contains("potato"))
        XCTAssertFalse(potato.contains("apple"))
        XCTAssertEqual(profile("patates").verifiedTerms(for: "patates"), potato)

        assertDetected([
            ("pomme", "Sugar, apple juice concentrate"), ("pommes", "purée de pommes"),
            ("pomme", "vinaigre de cidre"), ("pommes", "pectine de pomme"),
            ("pomme", "pommes de terre, pomme"),
            ("pomme de terre", "Potatoes, canola oil"), ("pomme de terre", "fécule de pommes de terre"),
        ])
        assertClear([
            ("pomme", "pommes de terre, sel"), ("pommes", "potato starch"), ("pomme", "pomme-cannelle"),
            ("pomme de terre", "jus de pomme, apple"), ("pomme de terre", "patates douces, sweet potato"),
        ])
    }

    func testSingularPluralAndLanguageLeadToTheSameFood() {
        for (first, second) in [("fraise", "strawberries"), ("cerises", "cherry"), ("poireaux", "leek"),
                                ("choux", "cabbage"), ("tomates", "tomatoes"), ("blé d'Inde", "maïs"),
                                ("melon d'eau", "watermelon"), ("bleuets", "blueberry"), ("érable", "maple")] {
            XCTAssertTrue(FoodNames.isSameFood(first, second), "\(first) / \(second)")
        }
        XCTAssertFalse(FoodNames.isSameFood("pomme", "pomme de terre"))
        XCTAssertFalse(FoodNames.isSameFood("codéine", "codéine"))
    }

    func testEverydayFoodsAreInTheBase() {
        for name in ["ail", "oignon", "tomate", "kiwi", "banane", "fraise", "pêche", "avocat", "ananas", "mangue",
                     "raisin", "orange", "citron", "carotte", "céleri", "maïs", "riz", "pois", "lentilles",
                     "pois chiches", "haricots", "gourgane", "champignons", "poulet", "boeuf", "porc", "agneau",
                     "gélatine", "cannelle", "vanille", "cumin", "poivre", "piment", "cacao", "chocolat", "café",
                     "thé", "miel", "sucre", "canola", "tournesol", "huile de palme", "noix de coco", "levure",
                     "aspartame", "MSG", "carmin", "tartrazine", "cantaloup", "caféine", "alcool", "canneberge"] {
            XCTAssertNotEqual(profile(name).source(for: name), .none, name)
        }
    }

    func testDerivedNamesAreFound() {
        assertDetected([
            ("maïs", "corn syrup"), ("maïs", "amidon de maïs"), ("blé d'Inde", "maltodextrine de maïs"),
            ("cerise", "dried cherries"), ("poireau", "poireaux"), ("fraise", "strawberries"),
            ("porc", "gélatine de porc"), ("porc", "saindoux"), ("poivron", "paprika"),
            ("pois chiche", "houmous"), ("MSG", "glutamate monosodique"), ("carmin", "cochineal"),
            ("thé", "green tea extract"), ("thé", "thé noir"), ("miel", "honey"), ("raisin", "sultanas"),
            ("noix de coco", "lait de coco"), ("cacao", "chocolate chips"), ("ail", "garlic powder"),
        ])
    }

    func testOtherFoodsWithASimilarName() {
        assertClear([
            ("thé", "Remove the lid"), ("maïs", "meilleur avant: mai 2027"), ("cerise", "tomates cerises"),
            ("poivre", "red bell peppers"), ("citron", "citron vert"), ("orange", "carottes oranges"),
            ("pois", "pois chiches"), ("haricot", "cocoa beans"), ("raisin", "grape tomatoes"),
            ("datte", "Best before date: 2027"), ("poire", "prickly pear"), ("levure", "levure chimique"),
            ("alcool", "vinaigre de vin blanc"), ("miel", "melon miel"), ("porc", "champignon"),
        ])
    }

    func testUserCanAddAndRemoveNames() {
        var profile = profile("pommes")
        profile.addTerm(" Compotine ", to: "pommes")
        XCTAssertEqual(profile.customTerms(for: "pomme"), ["compotine"])
        XCTAssertTrue(ingredientsContain("pommes", profile: profile, text: "compotine"))
        profile.addTerm("apples", to: "pommes")
        XCTAssertEqual(profile.customTerms(for: "pommes").count, 1, "already in the base")

        profile.removeTerm("cidre", from: "pommes")
        XCTAssertFalse(ingredientsContain("pommes", profile: profile, text: "vinaigre de cidre"))
        profile.removeTerm("pomme", from: "pommes")
        XCTAssertTrue(ingredientsContain("pommes", profile: profile, text: "pomme"), "the entry itself stays")
        profile.addTerm("Cidre", to: "pommes")
        XCTAssertEqual(profile.removedTerms, [:])
        XCTAssertEqual(profile.customTerms(for: "pommes"), ["compotine"])

        profile.removeTerm("compotine", from: "pommes")
        XCTAssertEqual(profile.customTerms, [:])
    }

    func testPriorityAllergenNamesAreLocked() {
        var profile = profile("lait")
        profile.removeTerm("caséine", from: "lait")
        XCTAssertTrue(ingredientsContain("lait", profile: profile, text: "caséine"))
        profile.addTerm("kéfiro", to: "lait")
        XCTAssertTrue(ingredientsContain("lait", profile: profile, text: "kéfiro"))
    }

    /// Names invented by the AI in earlier builds must not be used, nor saved again.
    func testOldAINamesAreErasedAndChangesAreSaved() throws {
        let saved = #"[{"id":"a","name":"Moi","allergies":["pomme"],"intolerances":[],"synonyms":{"pomme":["potato","potato starch"]}}]"#
        var profiles = try JSONDecoder().decode([Profile].self, from: Data(saved.utf8))
        XCTAssertFalse(ingredientsContain("pomme", profile: profiles[0], text: "potato starch"))
        profiles[0].addTerm("compotine", to: "pomme")
        profiles[0].removeTerm("cidre", from: "pomme")
        let data = try JSONEncoder().encode(profiles)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("potato"))
        XCTAssertEqual(try JSONDecoder().decode([Profile].self, from: data), profiles)
    }

    func testHighlights() {
        let text = "Pommes de terre, purée de pommes, Œufs, tomates CERISES, Cherries"
        func words(_ entry: String) -> [String] {
            termRanges(for: entry, profile: profile(entry), in: text).map { String(text[$0]) }
        }
        XCTAssertEqual(words("pomme"), ["pommes"])
        XCTAssertEqual(words("cerise"), ["Cherries"])
        XCTAssertEqual(words("oeufs").first, "Œufs")
    }

    func testAIFindingsGoToTheRightEntry() {
        let profiles = [profile("pomme"), Profile(id: "2", name: "Léa", allergies: ["pomme de terre"], intolerances: [])]
        let merged = mergeWithAIFindings(keywordResults: [], aiDetected: ["Pommes de terre"], profiles: profiles)
        XCTAssertEqual(merged.map(\.profileName), ["Léa"])
        XCTAssertEqual(merged.first?.aiOnlyAllergies, ["pomme de terre"])
    }

    func testScanStaysFast() {
        let entries = ["champignon", "viande", "alcool", "légumineuses", "piment", "agrumes", "chou", "pomme"]
        let profile = Profile(id: "1", name: "Test", allergies: entries, intolerances: [])
        let text = String(repeating: "farine, sucre, huile de canola, sel, extrait de levure, ", count: 25)
        let start = Date()
        _ = detectAllProfiles([profile], ingredientsText: text, allergenTags: ["en:gluten"])
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
    }
}
