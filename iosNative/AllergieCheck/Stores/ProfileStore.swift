// ProfileStore.swift — Profile CRUD with UserDefaults + iCloud KV Store sync

import Foundation
import Observation

@MainActor
@Observable
class ProfileStore {
    var profiles: [Profile] = []
    var loaded = false

    private let storageKey = "allergie-check-profiles"
    private let iCloud = NSUbiquitousKeyValueStore.default

    init() {
        loadProfiles()
        startObservingICloud()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Persistence

    private func loadProfiles() {
        // Load instantly from UserDefaults (always available)
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([Profile].self, from: data),
           !decoded.isEmpty {
            profiles = decoded
        } else {
            profiles = [Profile(id: Profile.makeId(), name: "Moi", allergies: [], intolerances: [])]
        }
        loaded = true

        // Sync from iCloud in background (may be newer from another device)
        syncFromICloud()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(profiles) else { return }
        // Always save to UserDefaults (instant, always available)
        UserDefaults.standard.set(data, forKey: storageKey)
        // Also push to iCloud KV Store (if available)
        iCloud.set(data, forKey: storageKey)
        iCloud.synchronize()
    }

    // MARK: - iCloud sync

    private func startObservingICloud() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(iCloudDidChange(_:)),
            name: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: iCloud
        )
        iCloud.synchronize()
    }

    /// nonisolated: iCloud does not guarantee that this arrives on the main thread,
    /// and Swift 6 stops the app when a main-actor method is entered from another one.
    @objc private nonisolated func iCloudDidChange(_ notification: Notification) {
        // Another device changed the profiles — merge in
        Task { @MainActor in self.syncFromICloud() }
    }

    private func syncFromICloud() {
        guard let data = iCloud.data(forKey: storageKey),
              let remote = try? JSONDecoder().decode([Profile].self, from: data),
              !remote.isEmpty else { return }

        // Only update if remote data differs from local
        if let localData = try? JSONEncoder().encode(profiles),
           localData == data { return }

        profiles = remote
        // Keep UserDefaults in sync
        if let freshData = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(freshData, forKey: storageKey)
        }
    }

    // MARK: - Computed

    var myProfile: Profile? { profiles.first }
    var familyProfiles: [Profile] { Array(profiles.dropFirst()) }

    /// Profiles that have at least one allergen or intolerance configured.
    var activeProfiles: [Profile] {
        profiles.filter { !$0.allergies.isEmpty || !$0.intolerances.isEmpty }
    }

    // MARK: - CRUD

    func addProfile(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        profiles.append(Profile(id: Profile.makeId(), name: trimmed, allergies: [], intolerances: []))
        save()
    }

    func removeProfile(id: String) {
        guard profiles.count > 1 else { return }
        profiles.removeAll { $0.id == id }
        save()
    }

    func updateProfileName(id: String, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[index].name = trimmed
        save()
    }

    func addAllergy(profileId: String, allergen: String) {
        let trimmed = allergen.trimmingCharacters(in: .whitespaces).lowercased()
        guard !trimmed.isEmpty else { return }
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return }
        guard !profiles[index].allergies.contains(where: { $0.lowercased() == trimmed }) else { return }
        profiles[index].allergies.append(trimmed)
        save()
    }

    func removeAllergy(profileId: String, allergen: String) {
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return }
        profiles[index].allergies.removeAll { $0 == allergen }
        profiles[index].forgetTerms(of: allergen)
        save()
    }

    func addIntolerance(profileId: String, allergen: String) {
        let trimmed = allergen.trimmingCharacters(in: .whitespaces).lowercased()
        guard !trimmed.isEmpty else { return }
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return }
        guard !profiles[index].intolerances.contains(where: { $0.lowercased() == trimmed }) else { return }
        profiles[index].intolerances.append(trimmed)
        save()
    }

    func removeIntolerance(profileId: String, allergen: String) {
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return }
        profiles[index].intolerances.removeAll { $0 == allergen }
        profiles[index].forgetTerms(of: allergen)
        save()
    }

    func setAlertTraces(_ on: Bool, profileId: String) {
        update(profileId) { $0.alertTraces = on }
    }

    // MARK: - Derived names

    func addTerm(_ term: String, to entry: String, profileId: String) {
        update(profileId) { $0.addTerm(term, to: entry) }
    }

    func removeTerm(_ term: String, from entry: String, profileId: String) {
        update(profileId) { $0.removeTerm(term, from: entry) }
    }

    func restoreTerm(_ term: String, to entry: String, profileId: String) {
        update(profileId) { $0.restoreTerm(term, to: entry) }
    }

    private func update(_ id: String, _ change: (inout Profile) -> Void) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        change(&profiles[index])
        save()
    }
}
