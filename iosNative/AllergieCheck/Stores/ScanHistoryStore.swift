// ScanHistoryStore.swift — Checked products, kept for three months in a file on the phone

import Foundation
import Observation

@MainActor
@Observable
final class ScanHistoryStore {
    /// Most recent first.
    private(set) var scans: [ScanResult] = []

    private let file: URL
    private static let oldStorageKey = "allergie-check-recent-scans"

    init(file: URL = URL.applicationSupportDirectory.appending(path: "scan-history.json")) {
        self.file = file
        load()
    }

    /// Without the products checked more than three months ago.
    nonisolated static func recent(_ scans: [ScanResult], now: Date = Date()) -> [ScanResult] {
        guard let limit = Calendar.current.date(byAdding: .month, value: -3, to: now) else { return scans }
        return scans.filter { $0.scannedAt >= limit }
    }

    func removeOldScans() {
        let kept = Self.recent(scans)
        guard kept.count != scans.count else { return }
        scans = kept
        save()
    }

    func remove(id: String) {
        scans.removeAll { $0.id == id }
        save()
    }

    /// Undoes a removal.
    func restore(_ scan: ScanResult) {
        guard !scans.contains(where: { $0.id == scan.id || $0.barcode == scan.barcode }) else { return }
        scans.append(scan)
        scans.sort { $0.scannedAt > $1.scannedAt }
        save()
    }

    /// A product checked again replaces its previous entry.
    func add(barcode: String, product: OFFProduct, source: ScanResult.ScanSource, aiFound: [String]) {
        scans.removeAll { $0.barcode == barcode }
        scans.insert(ScanResult(id: UUID().uuidString, barcode: barcode, productName: product.displayName,
                                source: source, scannedAt: Date(), productData: product, aiFound: aiFound), at: 0)
        scans = Self.recent(scans)
        save()
    }

    // MARK: - Persistence

    private func load() {
        // Versions before 0.9 kept ten products in the preferences
        let old = UserDefaults.standard.data(forKey: Self.oldStorageKey)
        guard let data = (try? Data(contentsOf: file)) ?? old,
              let decoded = try? JSONDecoder().decode([ScanResult].self, from: data) else { return }
        scans = Self.recent(decoded)
        if old != nil, save() { UserDefaults.standard.removeObject(forKey: Self.oldStorageKey) }
    }

    @discardableResult
    private func save() -> Bool {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(scans).write(to: file, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
