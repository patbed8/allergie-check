// NamesSheet.swift — The names watched for one food

import SwiftUI

struct NamesSheet: View {
    let allergen: String
    let profile: Profile
    let profileStore: ProfileStore
    let t: Labels
    let onRemoveFood: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""
    @State private var isSuggesting = false
    @State private var suggestions: [String]? = nil

    private var liveProfile: Profile {
        profileStore.profiles.first(where: { $0.id == profile.id }) ?? profile
    }

    private var source: Profile.TermSource { liveProfile.source(for: allergen) }

    private var note: String {
        switch source {
        case .catalog: t.namesFixedNote
        case .foodNames: t.namesBaseNote
        case .none: t.namesUnknownNote
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(note)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    verifiedNames
                    customNames
                    addField
                    if source == .none && SynonymService.isAvailable { aiSuggestions }
                    removedNames

                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.namesIncomplete)
                        if source == .foodNames {
                            Link(t.namesSource, destination: URL(string: "https://world.openfoodfacts.org")!)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Button(t.removeFood, role: .destructive) {
                        dismiss()
                        onRemoveFood()
                    }
                    .buttonStyle(.second)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .background(Theme.background)
            .navigationTitle(t.display(allergen))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(t.done) { dismiss() }
                }
            }
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private var verifiedNames: some View {
        let names = liveProfile.verifiedTerms(for: allergen)
        if !names.isEmpty {
            FlowLayout(spacing: 8) {
                ForEach(names, id: \.self) { name in
                    if liveProfile.canRemove(name, from: allergen) {
                        chip(name, icon: "xmark") {
                            profileStore.removeTerm(name, from: allergen, profileId: profile.id)
                        }
                    } else {
                        chipLabel(name, icon: nil)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var customNames: some View {
        let names = liveProfile.customTerms(for: allergen)
        if !names.isEmpty {
            section(t.namesMine) {
                ForEach(names, id: \.self) { name in
                    chip(name, icon: "xmark") {
                        profileStore.removeTerm(name, from: allergen, profileId: profile.id)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var removedNames: some View {
        let names = source == .foodNames ? liveProfile.removedTerms(for: allergen) : []
        if !names.isEmpty {
            section(t.namesRemoved) {
                ForEach(names, id: \.self) { name in
                    chip(name, icon: "arrow.uturn.backward") {
                        profileStore.restoreTerm(name, to: allergen, profileId: profile.id)
                    }
                    .opacity(0.6)
                }
            }
        }
    }

    private var addField: some View {
        HStack(spacing: 8) {
            TextField(t.namesAdd, text: $newName)
                .textFieldStyle(.roundedBorder)
                .onSubmit { addName() }
            Button { addName() } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderedProminent)
            .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel(t.namesAdd)
        }
    }

    @ViewBuilder
    private var aiSuggestions: some View {
        if isSuggesting {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(t.namesSuggesting)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else if let suggestions {
            let pending = suggestions.filter { !liveProfile.searchTerms(for: allergen).contains($0) }
            if suggestions.isEmpty {
                Text(t.namesNoSuggestions)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if !pending.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    section(t.namesSuggestions) {
                        ForEach(pending, id: \.self) { name in
                            chip(name, icon: "plus") {
                                profileStore.addTerm(name, to: allergen, profileId: profile.id)
                            }
                        }
                    }
                    Text(t.namesSuggestionsNote)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            Button {
                Task {
                    isSuggesting = true
                    var seen: Set<String> = []
                    suggestions = await SynonymService.generateSynonyms(for: allergen)
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { AllergenCatalog.normalize($0).count > 1 && seen.insert(AllergenCatalog.normalize($0)).inserted }
                    isSuggesting = false
                }
            } label: {
                Label(t.namesSuggest, systemImage: "sparkles")
                    .font(.subheadline)
            }
        }
    }

    // MARK: - Helpers

    private func addName() {
        profileStore.addTerm(newName, to: allergen, profileId: profile.id)
        newName = ""
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.semibold)
            FlowLayout(spacing: 8) { content() }
        }
    }

    private func chip(_ name: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { chipLabel(name, icon: icon) }
            .buttonStyle(.plain)
    }

    private func chipLabel(_ name: String, icon: String?) -> some View {
        HStack(spacing: 6) {
            Text(name)
                .font(.subheadline)
            if let icon {
                Image(systemName: icon)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .frame(minHeight: 36)
        .background(Theme.card)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Color(.separator), lineWidth: 0.5))
    }
}
