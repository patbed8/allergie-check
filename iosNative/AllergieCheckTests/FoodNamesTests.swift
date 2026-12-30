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
            ("pomme", "pommes de terre, sel"), ("pommes", "potato starch"),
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
            ("poivre", "red bell peppers"), ("citron", "citron vert"),
            ("pois", "pois chiches"), ("haricot", "cocoa beans"), ("raisin", "grape tomatoes"),
            ("datte", "Best before date: 2027"), ("poire", "prickly pear"), ("levure", "levure chimique"),
            ("alcool", "vinaigre de vin blanc"), ("porc", "champignon"),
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

    func testAppleSauceAndPotatoLabels() {
        for entry in ["pomme", "pommes", "apple"] {
            assertDetected([
                (entry, "Compote de pommes, sucre"), (entry, "compote de pomme"), (entry, "COMPOTE DE POMMES/APPLESAUCE"),
                (entry, "Sugar, applesauce, salt"), (entry, "unsweetened apple sauce"),
            ])
            assertClear([
                (entry, "Pommes de terre, huile de canola, sel"), (entry, "pomme de terre"), (entry, "POMMES DE TERRE/POTATOES"),
                (entry, "flocons de pommes de terre déshydratées"), (entry, "fécule de pomme de terre"), (entry, "pineapple juice"),
            ])
        }
    }

    /// English names written as one word ("applesauce", "cornstarch") hold the food but not as a separate word.
    func testOneWordCompounds() {
        assertDetected([
            ("maïs", "cornstarch"), ("maïs", "cornflakes"), ("maïs", "cornmeal"), ("citron", "lemonade"),
            ("gourgane", "broadbeans"), ("menthe", "peppermint oil"), ("boeuf", "beefsteak"), ("dinde", "dindonneau"),
            ("lait", "milkfat"), ("lait", "butterfat"), ("lait", "cheesecake"), ("oeufs", "eggnog"), ("soya", "soymilk"),
            ("poisson", "catfish"), ("morue", "codfish"), ("crabe", "crabmeat"), ("gluten", "malted milk powder"),
            ("blé", "wheatgerm"), ("avoine", "oatmilk"),
        ])
        assertClear([
            ("oeufs", "eggplant"), ("noix", "coconut, nutmeg, doughnut"), ("blé", "buckwheat"),
            ("raisin", "grapefruit"), ("lait", "laitue"), ("gluten", "maltodextrin, maltose"), ("poire", "pearl barley"),
        ])
    }

    /// Names that hold the word of another food, found by comparing the whole base with itself.
    func testNamesThatHoldTheWordOfAnotherFood() {
        assertClear([
            ("pomme", "pommes duchesse"),
            ("cerise", "cerises de terre"), ("cerise", "acerola cherry powder"), ("prune", "natal plum"),
            ("bleuet", "fleurs de bleuet"), ("canneberge", "cranberry beans"), ("banane", "échalote banane"),
            ("mûre", "tomates bien mûres"), ("orange", "orange roughy"),
            ("citron", "lemon grass"), ("lime", "lime blossom"), ("noix de coco", "haricots coco"),
            ("maïs", "corne de gazelle"), ("maïs", "corned beef"), ("maïs", "dextrose de blé"), ("riz", "riz de chou-fleur"),
            ("pomme de terre", "frites de patates douces"), ("tomate", "tree tomato"), ("poivre", "menthe poivrée"),
            ("chou", "chou palmiste"), ("chou", "choux à la crème"), ("laitue", "lamb's lettuce"), ("lentille", "lentilles d'eau"),
            ("haricot", "edamame beans"), ("haricot", "fèves de cacao"), ("champignon", "truffes au chocolat"),
            ("porc", "jambon de dinde"), ("porc", "serrano peppers"), ("boeuf", "tomates cœur de bœuf"),
            ("poulet", "lait de poule"), ("canard", "Bombay duck"), ("safran", "safran des Indes"),
            ("thé", "herbal tea"), ("miel", "honeydew melon"), ("huile de palme", "sucre de palme"),
            ("artichaut", "Jerusalem artichoke"), ("châtaigne", "water chestnuts"), ("asperge", "asperges de mer"),
            ("lait", "beurre d'érable"), ("lait", "crème de marrons"), ("lait", "maple butter"), ("lait", "haricots beurre"),
            ("lait", "tête fromagée"), ("lait", "head cheese"), ("lait", "cream soda"), ("lait", "bean curd"),
            ("lait", "laits de quinoa"), ("noix", "noix de Saint-Jacques"), ("noix", "noix de kola"), ("noix", "tiger nuts"),
            ("noix", "shea nut oil"), ("blé", "semoule de maïs"), ("blé", "corn semolina"),
            ("gluten", "bière d'épinette"), ("gluten", "ginger beer"), ("poisson", "caviar d'aubergine"),
            ("poisson", "groseilles à maquereau"), ("mollusques", "oyster mushrooms"),
            ("morue", "code 123"), ("noix", "nute"),
            ("caille", "lait caillé"), ("cheval", "horse mackerel"),
            ("fruit de la passion", "made with passion"), ("lait", "poire Beurré Bosc"),
            ("poisson", "roe deer"), ("lait", "miel de Franche-Comté"), ("pomme de terre", "sole frite"), ("bison", "Buffalo sauce"),
        ])
    }

    /// The same words without the misleading part must still raise the alert.
    func testRealFoodsNextToMisleadingNames() {
        assertDetected([
            ("pomme", "pommes duchesse, pomme"), ("lait", "beurre d'érable, beurre"), ("lait", "soupe à la crème de citrouille"),
            ("lait", "almond milk chocolate"), ("lait", "crème, marrons"), ("noix", "noix de kola, noix"),
            ("blé", "semoule de blé"), ("blé", "semoule"), ("gluten", "ginger beer, beer"), ("poisson", "caviar"),
            ("mollusques", "oyster sauce"), ("safran", "safran des Indes, safran"), ("poivre", "menthe poivrée, poivre"),
            ("mollusques", "noix de Saint-Jacques"), ("curcuma", "safran des Indes"), ("orange", "lentilles, oranges"),
        ])
    }

    /// These names may also describe a mix that holds the real food: when in doubt, keep the alert.
    func testNamesThatMayHoldTheRealFoodKeepTheAlert() {
        assertDetected([
            ("pomme", "pomme-cannelle"), ("cannelle", "pomme cannelle"), ("pomme", "saveur pomme-cannelle"),
            ("pomme", "apple cinnamon"), ("pomme", "cinnamon apple"), ("cannelle", "cinnamon apples"),
            ("pomme", "star apple"), ("pomme", "custard apple"), ("lait", "custard apple"), ("pomme", "chou pomme"),
            ("poire", "avocado pear"), ("pêche", "pêches en morceaux"), ("pêche", "arôme issu de la pêche"),
            ("orange", "carotte orange"), ("orange", "lentilles oranges"), ("orange", "carottes oranges"),
            ("citron", "thym citron"), ("mûre", "pomme mûre"), ("mûre", "pêche-mûre"), ("raisin", "grape fruit snacks"),
            ("raisin", "currants"), ("bleuet", "bleuets des champs"), ("datte", "red dates"), ("maïs", "corn salad"),
            ("riz", "mélange de riz sauvage"), ("piment", "haricots au chili"), ("miel", "melon miel"),
            ("porc", "turkey bacon sandwich"), ("poulet", "pieds de poule"), ("caille", "cailles de Bourgogne"),
            ("érable", "maple leaf cookies"), ("poivre", "mélange 5 baies"), ("clou de girofle", "garlic cloves"),
            ("blé", "sucre semoule"), ("blé", "blé sarrasin"), ("noix", "contains soy nuts"), ("crabe", "crab apple salad"),
            ("lait", "crème d'amandes"), ("lait", "pecan butter tarts"), ("lait", "almond butter cookies"),
            ("lait", "banana milk"), ("lait", "almonds milk"), ("alcool", "ginger beer"),
        ])
    }

    /// OCR can lose the comma at the end of a line: a name must not hide the food across two lines.
    func testLineBreakNeverHidesAFood() {
        assertDetected([
            ("tomate", "tree\ntomato"), ("cerise", "cherry\ntomato"), ("pomme", "sugar\napple"), ("pomme", "water\napple"),
            ("lait", "almond\nmilk"), ("lait", "cocoa\nbutter"), ("noix", "cola\nnuts"), ("poisson", "roe\ndeer"),
        ])
        assertClear([
            ("pomme", "pommes de\nterre"), ("pomme", "pommes\nde terre"), ("pomme de terre", "sweet\npotatoes"),
            ("lait", "beurre de\ncacao"), ("noix", "noix de\ncoco"),
        ])
    }

    func testFoodsHiddenUnderAnotherName() {
        assertDetected([
            ("lait", "mozzarella"), ("lait", "ghee"), ("lait", "custard powder"), ("oeufs", "lait de poule"), ("oeufs", "aïoli"),
            ("soya", "sauce teriyaki"), ("sésame", "halva"), ("blé", "panko"), ("avoine", "gruau"), ("gluten", "bière"),
            ("poisson", "sauce Worcestershire"), ("poisson", "flounder"), ("crustacés", "scampi"), ("mollusques", "seiches"),
            ("noix", "massepain"), ("amande", "frangipane"), ("noix", "pralinés"), ("arachides", "beurre de pinottes"),
            ("pinottes", "peanut oil"), ("maïs", "glucose-fructose"), ("maïs", "maltodextrine"), ("maïs", "poudre à pâte"),
            ("pomme de terre", "fécule"), ("raisin", "vinaigre balsamique"), ("raisin", "vin blanc"), ("pêche", "nectarines"),
            ("porc", "tête fromagée"), ("boeuf", "smoked meat"), ("gélatine", "guimauves"), ("cacao", "enrobage chocolaté"),
            ("thé", "Eau, thé, sucre"), ("THÉ", "THÉ"), ("caféine", "thé"), ("curcuma", "indian saffron"),
            ("coriandre", "cilantro"), ("alcool", "extrait de vanille"), ("fromage", "cheddar"), ("piment", "sriracha"), ("sel", "Eau, sel"),
        ])
        assertClear([("thé", "the, thermal"), ("thé", "théobromine")])
    }

    func testAICannotTurnPotatoesIntoApples() {
        let profiles = [profile("pomme"), Profile(id: "2", name: "Léa", allergies: ["pomme de terre"], intolerances: [])]
        let text = "Pommes de terre, huile de canola, sel"
        let keywords = detectAllProfiles(profiles, ingredientsText: text, allergenTags: nil)
        for answer in [["pomme"], ["Pommes de terre"], ["apple", "pomme", "pomme de terre"], []] {
            let merged = mergeWithAIFindings(keywordResults: keywords, aiDetected: answer, profiles: profiles, ingredientsText: text)
            XCTAssertEqual(merged.map(\.profileName), ["Léa"], "\(answer)")
            XCTAssertEqual(merged.first?.aiOnlyAllergies, [], "\(answer)")
        }
    }

    /// Another profile's own names must not confirm a finding for this one.
    func testAIFindingsAreCheckedPerProfile() {
        var other = Profile(id: "2", name: "Léa", allergies: ["pomme"], intolerances: [])
        other.addTerm("potato", to: "pomme")
        let merged = mergeWithAIFindings(keywordResults: [], aiDetected: ["pomme"], profiles: [profile("pomme"), other],
                                         ingredientsText: "potato starch")
        XCTAssertEqual(merged.map(\.profileName), ["Léa"])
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
