// ChoosePeople.swift — "Vérifier pour": who the products are checked for, at the top left of every page

import SwiftUI

/// Names the people the products are checked for. The list to change them drops down from it.
struct ChoosePeopleButton: View {
    let profileStore: ProfileStore
    let t: Labels
    var isOverCamera = false
    @Binding var isOpen: Bool

    private var title: String {
        let chosen = profileStore.chosenProfiles
        if chosen.isEmpty { return t.nobody }
        if chosen.count == profileStore.profiles.count && chosen.count > 1 { return t.everyone }
        return chosen.count > 2 ? t.people(chosen.count) : t.list(chosen.map(\.name))
    }

    var body: some View {
        Button { isOpen = true } label: {
            if isOverCamera {
                label
                    .padding(.leading, 8)
                    .padding(.trailing, 14)
                    .frame(minHeight: 44)
                    .overCamera()
            } else {
                label
                    .foregroundStyle(Color.primary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.checkFor(title))
        .popover(isPresented: $isOpen, arrowEdge: .top) {
            PeopleList(profileStore: profileStore, t: t)
                // Without this, an iPhone shows a sheet from the bottom
                .presentationCompactAdaptation(.popover)
        }
    }

    private var label: some View {
        HStack(spacing: 6) {
            HStack(spacing: -8) {
                ForEach(Array(profileStore.profiles.enumerated().prefix(4)), id: \.element.id) { index, profile in
                    Avatar(profile: profile, index: index, size: 28)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                        .opacity(profileStore.excludedIds.contains(profile.id) ? 0.35 : 1)
                }
            }
            Text(title)
                .font(isOverCamera ? .body.weight(.semibold) : .subheadline.weight(.semibold))
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.footnote.weight(.bold))
        }
    }
}

/// The same button in the bar of the pages that have one, beside the back button.
struct ChoosePeopleItem: ToolbarContent {
    let profileStore: ProfileStore
    let t: Labels
    @Binding var isOpen: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            ChoosePeopleButton(profileStore: profileStore, t: t, isOpen: $isOpen)
        }
    }
}

private struct PeopleList: View {
    let profileStore: ProfileStore
    let t: Labels
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // A list that fits is shown whole; a longer one scrolls
        if profileStore.profiles.count > 5 || textSize.isAccessibilitySize {
            ScrollView { rows }
                .frame(width: 300, height: 420)
        } else {
            rows
                .frame(width: 300)
        }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(t.checkFor)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 16)
                .padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(profileStore.profiles.enumerated()), id: \.element.id) { index, profile in
                row(profile, index: index)
            }
            Divider()
                .padding(.top, 4)
            Text(t.checkForNote)
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 12)
        }
        .padding(.horizontal, 16)
    }

    private func row(_ profile: Profile, index: Int) -> some View {
        let isChosen = !profileStore.excludedIds.contains(profile.id)
        let foods = (profile.allergies + profile.intolerances).map(t.display)
        return Button {
            profileStore.setChosen(!isChosen, profileId: profile.id)
        } label: {
            HStack(spacing: 12) {
                Avatar(profile: profile, index: index, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.name)
                        .fontWeight(.semibold)
                    Text(foods.isEmpty ? t.noFood : foods.joined(separator: ", "))
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isChosen ? Theme.accent : Theme.secondary)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
