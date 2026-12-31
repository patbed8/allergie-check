// ScanFlow.swift — From a barcode or a photo to a checked product

import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class ScanFlow {
    enum Failure {
        case notFound, network, noText, unreadable
    }

    enum Phase: Equatable {
        case loading(isLabel: Bool)
        case product
        case failed(Failure)
    }

    private(set) var phase = Phase.product
    private(set) var product: OFFProduct?
    private(set) var barcode = ""
    private(set) var source = ScanResult.ScanSource.barcode
    private(set) var aiFound: [String] = []
    /// Text and photo of the label, for the products read from a photo.
    private(set) var labelText: String?
    private(set) var labelPhoto: UIImage?
    /// The label photo of a product already on screen could not be read.
    private(set) var photoFailure: Failure?

    private let profileStore: ProfileStore
    private let history: ScanHistoryStore
    /// The answer of a scan that was left in the meantime must not replace the next one.
    private var current = UUID()

    init(profileStore: ProfileStore, history: ScanHistoryStore) {
        self.profileStore = profileStore
        self.history = history
    }

    // MARK: - Actions

    func scan(_ barcode: String) {
        let id = begin(isLabel: false)
        self.barcode = barcode
        source = .barcode
        Task {
            do {
                let fetched = try await OpenFoodFactsService.fetchProduct(barcode: barcode)
                let found = await askAI(fetched)
                guard current == id else { return }
                finish(fetched, aiFound: found)
            } catch OpenFoodFactsError.notFound {
                if current == id { phase = .failed(.notFound) }
            } catch {
                if current == id { phase = .failed(.network) }
            }
        }
    }

    func read(_ photo: UIImage) {
        let id = begin(isLabel: true)
        barcode = "ocr-\(Date().timeIntervalSince1970)"
        source = .ocr
        labelPhoto = photo
        Task {
            do {
                let label = try await readLabel(photo)
                let name = Labels(lang: .current).ocrProductName
                let product = OFFProduct(productName: name, productNameFr: name,
                                         ingredientsText: label.ingredients, allergensTags: [])
                let found = await askAI(product)
                guard current == id else { return }
                labelText = label.text
                finish(product, aiFound: found)
            } catch OCRService.OCRError.noTextFound {
                if current == id { phase = .failed(.noText) }
            } catch {
                if current == id { phase = .failed(.unreadable) }
            }
        }
    }

    /// Adds the ingredients read on the label to a product whose record has none.
    func complete(with photo: UIImage) {
        guard let original = product else { return read(photo) }
        let id = UUID()
        current = id
        phase = .loading(isLabel: true)
        photoFailure = nil
        Task {
            do {
                let label = try await readLabel(photo)
                let merged = OFFProduct(productName: original.productName, productNameFr: original.productNameFr,
                                        ingredientsText: label.ingredients, allergensTags: original.allergensTags,
                                        tracesTags: original.tracesTags)
                let found = await askAI(merged)
                guard current == id else { return }
                labelText = label.text
                labelPhoto = photo
                finish(merged, aiFound: found)
            } catch {
                guard current == id else { return }
                if case OCRService.OCRError.noTextFound = error { photoFailure = .noText } else { photoFailure = .unreadable }
                phase = .product
            }
        }
    }

    func open(_ scan: ScanResult) {
        _ = begin(isLabel: false)
        barcode = scan.barcode
        source = scan.source
        product = scan.productData ?? OFFProduct(productName: scan.productName, productNameFr: nil,
                                                 ingredientsText: nil, allergensTags: nil)
        aiFound = scan.aiFound ?? []
        phase = .product
    }

    // MARK: - Steps

    private func begin(isLabel: Bool) -> UUID {
        let id = UUID()
        current = id
        phase = .loading(isLabel: isLabel)
        product = nil
        aiFound = []
        labelText = nil
        labelPhoto = nil
        photoFailure = nil
        return id
    }

    private func finish(_ product: OFFProduct, aiFound: [String]) {
        self.product = product
        self.aiFound = aiFound
        phase = .product
        history.add(barcode: barcode, product: product, source: source, aiFound: aiFound)
    }

    /// The AI adds to the keywords, for everyone: a person can be chosen after the scan.
    private func askAI(_ product: OFFProduct) async -> [String] {
        let profiles = profileStore.activeProfiles
        // "May contain" statements are handled by the keywords only
        let text = splitTraces(product.ingredientsText ?? "").ingredients
        guard !profiles.isEmpty, !text.isEmpty, await OnDeviceAIService.getProvider() == .apple else { return [] }
        return await OnDeviceAIService.analyzeWithAppleIntelligence(ingredientsText: text, profiles: profiles)
    }

    private func readLabel(_ photo: UIImage) async throws -> (text: String, ingredients: String) {
        let text = try await OCRService.recognizeText(from: photo)
        let extracted = await OnDeviceAIService.getProvider() == .apple
            ? await OnDeviceAIService.extractIngredientsFromOCR(fullText: text)
            : OnDeviceAIService.extractIngredientsKeyword(fullText: text)
        return (text, addingTraceStatements(to: extracted ?? text, from: text))
    }
}
