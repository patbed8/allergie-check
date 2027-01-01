// AllergieCheckApp.swift — App entry point

import SwiftUI

@main
struct AllergieCheckApp: App {
    @State private var profileStore: ProfileStore
    @State private var history: ScanHistoryStore
    /// One for each camera, so that a tab keeps its own result.
    @State private var barcodeFlow: ScanFlow
    @State private var labelFlow: ScanFlow

    init() {
        AppLanguage.keepOldDefault()
        let profiles = ProfileStore(), history = ScanHistoryStore()
        _profileStore = State(initialValue: profiles)
        _history = State(initialValue: history)
        _barcodeFlow = State(initialValue: ScanFlow(profileStore: profiles, history: history))
        _labelFlow = State(initialValue: ScanFlow(profileStore: profiles, history: history))
    }

    var body: some Scene {
        WindowGroup {
            ContentView(profileStore: profileStore, history: history, barcodeFlow: barcodeFlow, labelFlow: labelFlow)
                .tint(Theme.accent)
        }
    }
}

struct ContentView: View {
    let profileStore: ProfileStore
    let history: ScanHistoryStore
    let barcodeFlow: ScanFlow
    let labelFlow: ScanFlow

    @AppStorage(AppLanguage.storageKey) private var language = ""
    @AppStorage("allergie-check-onboarding-done") private var onboardingDone = false

    var body: some View {
        let t = Labels(lang: AppLanguage.stored(language))
        // People who already have a profile, on this phone or in iCloud, go straight to the camera
        if onboardingDone || !profileStore.activeProfiles.isEmpty {
            MainTabs(profileStore: profileStore, history: history, barcodeFlow: barcodeFlow, labelFlow: labelFlow, t: t)
                .onAppear { onboardingDone = true }
        } else {
            OnboardingView(t: t) { name, allergies, intolerances in
                profileStore.finishOnboarding(name: name, allergies: allergies, intolerances: intolerances)
                onboardingDone = true
            }
        }
    }
}

/// The three tabs stay at the bottom of every page.
private struct MainTabs: View {
    let profileStore: ProfileStore
    let history: ScanHistoryStore
    let barcodeFlow: ScanFlow
    let labelFlow: ScanFlow
    let t: Labels

    private enum AppTab { case barcode, label, family }

    @State private var tab = AppTab.barcode
    @State private var barcodePath: [ScanRoute] = []
    @State private var labelPath: [ScanRoute] = []
    @State private var familyPath: [String] = []

    var body: some View {
        TabView(selection: $tab) {
            HomeView(profileStore: profileStore, history: history, flow: barcodeFlow, t: t,
                     isSelected: tab == .barcode, path: $barcodePath,
                     onPhotographLabel: photographLabel, onOpenFamily: { tab = .family })
                .tabItem { Label(t.barcodeTab, systemImage: "barcode.viewfinder") }
                .tag(AppTab.barcode)

            LabelView(profileStore: profileStore, flow: labelFlow, t: t,
                      isSelected: tab == .label, path: $labelPath,
                      onScan: scan, onOpenFamily: { tab = .family })
                .tabItem { Label(t.labelTab, systemImage: "doc.text") }
                .tag(AppTab.label)

            FamilyView(profileStore: profileStore, t: t, path: $familyPath)
                .tabItem { Label(t.family, systemImage: "person.2") }
                .tag(AppTab.family)
        }
        // Also when the person was deleted on another device
        .onChange(of: profileStore.profiles.map(\.id)) { old, new in
            Set(old).subtracting(new).forEach { PhotoStore.shared.remove($0) }
        }
    }

    private func scan() {
        labelPath = []
        barcodePath = []
        tab = .barcode
    }

    private func photographLabel() {
        barcodePath = []
        labelPath = []
        tab = .label
    }
}
