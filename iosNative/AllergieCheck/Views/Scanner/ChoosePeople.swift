// ChoosePeople.swift — "Tout le monde": who the products are checked for

import SwiftUI

/// Names the people the products are checked for, and opens the list to change them.
struct ChoosePeopleButton: View {
    let profileStore: ProfileStore
    let t: Labels
    let action: () -> Void

    private var title: String {
        let chosen = profileStore.chosenProfiles
        if chosen.isEmpty { return t.nobody }
        if chosen.count == profileStore.profiles.count && chosen.count > 1 { return t.everyone }
        return chosen.count > 2 ? t.people(chosen.count) : t.list(chosen.map(\.name))
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                HStack(spacing: -8) {
                    ForEach(Array(profileStore.profiles.enumerated().prefix(4)), id: \.element.id) { index, profile in
                        Avatar(name: profile.name, index: index, size: 28)
                            .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                            .opacity(profileStore.excludedIds.contains(profile.id) ? 0.35 : 1)
                    }
                }
                Text(title)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.bold))
            }
            .padding(.leading, 8)
            .padding(.trailing, 14)
            .frame(minHeight: 44)
            .overCamera()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.checkFor(title))
    }
}

struct ChoosePeopleSheet: View {
    let profileStore: ProfileStore
    let t: Labels
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Array(profileStore.profiles.enumerated()), id: \.element.id) { index, profile in
                        row(profile, index: index)
                    }
                } footer: {
                    Text(t.checkForNote)
                }
            }
            .navigationTitle(t.checkFor)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(t.done) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ profile: Profile, index: Int) -> some View {
        let isChosen = !profileStore.excludedIds.contains(profile.id)
        let foods = (profile.allergies + profile.intolerances).map(t.display)
        return Button {
            profileStore.setChosen(!isChosen, profileId: profile.id)
        } label: {
            HStack(spacing: 12) {
                Avatar(name: profile.name, index: index)
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.name)
                        .fontWeight(.semibold)
                    Text(foods.isEmpty ? t.noFood : foods.joined(separator: ", "))
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
                Spacer()
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isChosen ? Theme.accent : Theme.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
