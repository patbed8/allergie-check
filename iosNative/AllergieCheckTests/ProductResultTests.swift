// ProductResultTests.swift — What the product page, the history and the error report say

import XCTest
@testable import AllergieCheck

final class ProductResultTests: XCTestCase {

    private let fr = Labels(lang: .fr)
    private let camille = Profile(id: "1", name: "Camille", allergies: ["lait"], intolerances: [])
    private let noah = Profile(id: "2", name: "Noah", allergies: ["arachides"], intolerances: ["crème"])
    private let cookies = "Farine d'avoine, sucre, beurre, crème, sel. Peut contenir : arachides."

    private func product(_ ingredients: String?) -> OFFProduct {
        OFFProduct(productName: "Biscuits", productNameFr: "", ingredientsText: ingredients, allergensTags: [])
    }

    private func scan(_ product: OFFProduct?, date: Date = Date(), aiFound: [String]? = nil) -> ScanResult {
        ScanResult(id: UUID().uuidString, barcode: "0", productName: "Biscuits", source: .barcode,
                   scannedAt: date, productData: product, aiFound: aiFound)
    }

    // MARK: - Verdict

    func testTitles() {
        XCTAssertEqual(fr.title(Verdict(scan: scan(product(cookies)), profiles: [camille])), "Contient du lait")
        XCTAssertEqual(fr.title(Verdict(scan: scan(product("Sel. Peut contenir : arachides.")), profiles: [noah])),
                       "Peut contenir des arachides")
        XCTAssertEqual(fr.title(.contains(["lait", "œufs"])), "Contient du lait et des œufs")
        XCTAssertEqual(fr.title(.contains(["lait", "pomme"])), "Contient\u{00A0}: lait, pomme")
        XCTAssertEqual(Labels(lang: .en).title(.contains(["lait", "pomme"])), "Contains milk and pomme")
    }

    func testNeverSaysNothingDetectedWithoutIngredientsOrPeople() {
        XCTAssertEqual(Verdict(scan: scan(product(nil)), profiles: [camille]), .noIngredients)
        XCTAssertEqual(Verdict(scan: scan(nil), profiles: [camille]), .noIngredients)
        XCTAssertEqual(Verdict(scan: scan(product(cookies)), profiles: []), .noProfile)
        XCTAssertEqual(Verdict(scan: scan(product("Sel, eau")), profiles: [camille]), .nothing)
    }

    /// The history keeps what the AI found, when the text confirms it.
    func testSavedAIFindings() {
        let person = Profile(id: "3", name: "Moi", allergies: ["zorglub"], intolerances: [])
        let odd = product("Eau, zorglubine")
        XCTAssertEqual(Verdict(scan: scan(odd), profiles: [person]), .nothing)
        XCTAssertEqual(Verdict(scan: scan(odd, aiFound: ["zorglub"]), profiles: [person]), .contains(["zorglub"]))
        XCTAssertEqual(Verdict(scan: scan(product("Eau"), aiFound: ["zorglub"]), profiles: [person]), .nothing)
    }

    @MainActor
    func testCacheFollowsProfiles() {
        let cache = VerdictCache(), item = scan(product(cookies))
        XCTAssertEqual(cache.verdict(for: item, profiles: [camille]), .contains(["lait"]))
        var other = camille
        other.allergies = ["soya"]
        XCTAssertEqual(cache.verdict(for: item, profiles: [other]), .nothing)
        XCTAssertEqual(cache.verdict(for: item, profiles: []), .noProfile)
    }

    // MARK: - Highlighted words

    func testMarks() {
        let people = [camille, noah]
        let marks = labelMarks(in: cookies, results: checkProduct(product(cookies), profiles: people), profiles: people)
        XCTAssertEqual(marks.map { String(cookies[$0.range]) }, ["beurre", "crème", "arachides"])
        XCTAssertEqual(marks.map(\.isTrace), [false, false, true])
        XCTAssertEqual(marks[1].people, ["Camille", "Noah"])
        XCTAssertEqual(marks[1].entries, ["lait", "crème"])
    }

    func testMarkLinks() throws {
        for index in [0, 7, 12] {
            XCTAssertEqual(MarkLink.index(of: try XCTUnwrap(MarkLink.url(for: index))), index)
        }
        XCTAssertNil(MarkLink.index(of: URL(string: "https://example.com/3")!))
    }

    func testMarksNeverOverlap() {
        let person = Profile(id: "1", name: "Moi", allergies: ["lait", "soya", "blé", "gluten", "noix"], intolerances: [])
        let text = "Farine de blé, protéines de lait, lait écrémé, lécithine de soya, noix de cajou. Peut contenir : blé, lait."
        let marks = labelMarks(in: text, results: checkProduct(product(text), profiles: [person]), profiles: [person])
        XCTAssertFalse(marks.isEmpty)
        for (first, second) in zip(marks, marks.dropFirst()) {
            XCTAssertLessThanOrEqual(first.range.upperBound, second.range.lowerBound)
        }
    }

    // MARK: - Common allergens

    /// A button must watch the verified names of its family, in both languages.
    func testButtonsUseTheFixedList() {
        XCTAssertEqual(Set(CommonAllergen.all.map(\.id)).count, 13)
        for allergen in CommonAllergen.all {
            for name in [allergen.fr, allergen.en, allergen.fr.lowercased(), allergen.en.lowercased()] {
                XCTAssertEqual(AllergenCatalog.family(for: name)?.id, allergen.id, name)
                XCTAssertEqual(CommonAllergen.named(name)?.id, allergen.id, name)
            }
        }
        XCTAssertNil(CommonAllergen.named("lactose"))
    }

    // MARK: - History

    func testHistoryKeepsThreeMonths() {
        let now = Date(), day: TimeInterval = 86_400
        let recent = scan(nil, date: now - 80 * day), old = scan(nil, date: now - 100 * day)
        XCTAssertEqual(ScanHistoryStore.recent([recent, old], now: now).map(\.id), [recent.id])
    }

    @MainActor
    func testHistoryIsSavedAndRestored() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("history.json")

        let store = ScanHistoryStore(file: file)
        store.add(barcode: "1", product: product("Sel"), source: .barcode, aiFound: [])
        store.add(barcode: "2", product: product("Sel"), source: .barcode, aiFound: ["lait"])
        store.add(barcode: "1", product: product("Eau"), source: .barcode, aiFound: [])
        XCTAssertEqual(store.scans.map(\.barcode), ["1", "2"])
        XCTAssertEqual(store.scans[0].productName, "Biscuits")

        let removed = store.scans[1]
        store.remove(id: removed.id)
        XCTAssertEqual(ScanHistoryStore(file: file).scans.map(\.barcode), ["1"])
        store.restore(removed)
        XCTAssertEqual(ScanHistoryStore(file: file).scans, store.scans)
        XCTAssertEqual(store.scans.map(\.barcode), ["1", "2"])
    }

    /// Scans saved by 0.8 have no AI answer.
    func testOldScansStillOpen() throws {
        let old = #"[{"id":"a","barcode":"1","productName":"X","source":"ocr","scannedAt":700000000,"productData":{"product_name":"X","ingredients_text":"lait","allergens_tags":[]}}]"#
        let scans = try JSONDecoder().decode([ScanResult].self, from: Data(old.utf8))
        XCTAssertNil(scans[0].aiFound)
        XCTAssertEqual(Verdict(scan: scans[0], profiles: [camille]), .contains(["lait"]))
    }

    // MARK: - Error report

    func testReportNamesTheProductButNeverThePeople() throws {
        let people = [camille, noah], item = product(cookies + " A+B & C")
        let results = checkProduct(item, profiles: people)
        let report = ErrorReport(reason: .falseAlert, product: item, barcode: "055000000000", isLabel: false, results: results,
                                 verdict: Verdict(results: results, hasProfiles: true, hasIngredients: true), t: fr)
        for expected in ["Alerte de trop", "Biscuits", "055000000000", "arachides", cookies] {
            XCTAssertTrue(report.body.contains(expected), expected)
        }
        XCTAssertFalse(report.body.contains("Camille") || report.body.contains("Noah"))

        let url = try XCTUnwrap(report.mailto)
        XCTAssertTrue(url.absoluteString.hasPrefix("mailto:\(ErrorReport.address)?subject="))
        let body = URLComponents(string: url.absoluteString)?.queryItems?.first { $0.name == "body" }?.value
        XCTAssertEqual(body, report.body)
        XCTAssertFalse(url.absoluteString.contains("+"))
    }

    /// Everything is written in the app: the email only has to be sent.
    func testReportCarriesTheAnswers() {
        func body(_ food: String, _ comment: String) -> String {
            ErrorReport(reason: .missedAllergen, product: product(cookies), barcode: "1", isLabel: false, results: [],
                        verdict: .nothing, missedFood: food, comment: comment, t: fr).body
        }
        XCTAssertTrue(body(" sésame ", "Écrit en petit\n").contains("Aliment manqué : sésame\n"))
        XCTAssertTrue(body("sésame", "Écrit en petit\n").hasSuffix("Écrit en petit"))
        XCTAssertFalse(body("sésame", "  ").contains(fr.reportComment))
    }
}
