// ProfileStore.swift — Profile CRUD with UserDefaults + iCloud KV Store sync

import Foundation
import Observation

@MainActor
@Observable
class ProfileStore {
    var profiles: [Profile] = []
    var loaded = false

    /// People left out of the checks, on this phone only. Storing who is left out, rather than
    /// who is included, means that a new person is always checked.
    private(set) var excludedIds: Set<String> = []

    nonisolated static let storageKey = "allergie-check-profiles"
    private let excludedKey = "allergie-check-excluded-profiles"
    private let iCloud = NSUbiquitousKeyValueStore.default

    init() {
        excludedIds = Set(UserDefaults.standard.stringArray(forKey: excludedKey) ?? [])
        loadProfiles()
        startObservingICloud()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Persistence

    private func loadProfiles() {
        // Load instantly from UserDefaults (always available)
        if let data = UserDefaults.standard.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode([Profile].self, from: data),
           !decoded.isEmpty {
            profiles = decoded
        } else {
            profiles = [Self.emptyProfile()]
        }
        loaded = true

        // Sync from iCloud in background (may be newer from another device)
        syncFromICloud()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(profiles) else { return }
        // Always save to UserDefaults (instant, always available)
        UserDefaults.standard.set(data, forKey: Self.storageKey)
        // Also push to iCloud KV Store (if available)
        iCloud.set(data, forKey: Self.storageKey)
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
        guard let data = iCloud.data(forKey: Self.storageKey),
              let remote = try? JSONDecoder().decode([Profile].self, from: data),
              !remote.isEmpty else { return }

        // Only update if remote data differs from local
        if let localData = try? JSONEncoder().encode(profiles),
           localData == data { return }

        profiles = remote
        // Keep UserDefaults in sync
        if let freshData = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(freshData, forKey: Self.storageKey)
        }
    }

    // MARK: - Computed

    /// Profiles that have at least one allergen or intolerance configured.
    var activeProfiles: [Profile] {
        profiles.filter { !$0.allergies.isEmpty || !$0.intolerances.isEmpty }
    }

    /// The people chosen at the top of the camera.
    var chosenProfiles: [Profile] {
        profiles.filter { !excludedIds.contains($0.id) }
    }

    /// The people a product is checked for.
    var checkedProfiles: [Profile] {
        activeProfiles.filter { !excludedIds.contains($0.id) }
    }

    func setChosen(_ chosen: Bool, profileId: String) {
        if chosen { excludedIds.remove(profileId) } else { excludedIds.insert(profileId) }
        UserDefaults.standard.set(Array(excludedIds), forKey: excludedKey)
    }

    private static func emptyProfile(name: String = "Moi") -> Profile {
        Profile(id: Profile.makeId(), name: name, allergies: [], intolerances: [])
    }

    /// Saves the first person. Profiles that arrived from iCloud in the meantime are kept.
    func finishOnboarding(name: String, allergies: [String], intolerances: [String]) {
        var first = Self.emptyProfile(name: name)
        first.allergies = allergies
        first.intolerances = intolerances
        profiles = activeProfiles.isEmpty && profiles.count < 2 ? [first] : profiles + [first]
        save()
    }

    // MARK: - CRUD

    /// Returns the id of the new person.
    @discardableResult
    func addProfile(name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let profile = Self.emptyProfile(name: trimmed)
        profiles.append(profile)
        save()
        return profile.id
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

    /// A food is watched either as an allergy or as an intolerance, never both.
    func addFood(_ food: String, isIntolerance: Bool, profileId: String) {
        let name = food.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !name.isEmpty else { return }
        update(profileId) { profile in
            guard !(profile.allergies + profile.intolerances).contains(where: { $0.lowercased() == name }) else { return }
            if isIntolerance { profile.intolerances.append(name) } else { profile.allergies.append(name) }
        }
    }

    func removeFood(_ food: String, isIntolerance: Bool, profileId: String) {
        update(profileId) { profile in
            if isIntolerance {
                profile.intolerances.removeAll { $0 == food }
            } else {
                profile.allergies.removeAll { $0 == food }
            }
            profile.forgetTerms(of: food)
        }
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
