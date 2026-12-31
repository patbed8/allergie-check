// FoodPicker.swift — Common allergens as buttons, and a field for any other food

import SwiftUI

/// Used by the first launch and by "Ajouter un aliment".
struct FoodPicker: View {
    let allergies: [String]
    let intolerances: [String]
    let t: Labels
    let onAdd: (_ food: String, _ isIntolerance: Bool) -> Void
    let onRemove: (_ food: String, _ isIntolerance: Bool) -> Void

    @State private var isIntolerance = false
    @State private var typed = ""

    private var foods: [(name: String, isIntolerance: Bool)] {
        allergies.map { ($0, false) } + intolerances.map { ($0, true) }
    }

    /// The foods that have no button.
    private var others: [String] {
        foods.map(\.name).filter { CommonAllergen.named($0) == nil }
    }

    private var query: String { typed.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker(t.kind, selection: $isIntolerance) {
                Text(t.allergy).tag(false)
                Text(t.intolerance).tag(true)
            }
            .pickerStyle(.segmented)

            FlowLayout {
                ForEach(CommonAllergen.all) { allergen in
                    let matching = foods.filter { CommonAllergen.named($0.name)?.id == allergen.id }
                    ChoiceChip(title: t.name(allergen), isOn: !matching.isEmpty) {
                        if matching.isEmpty {
                            onAdd(t.name(allergen), isIntolerance)
                        } else {
                            matching.forEach { onRemove($0.name, $0.isIntolerance) }
                        }
                    }
                }
            }

            TextField(t.otherFood, text: $typed)
                .submitLabel(.done)
                .autocorrectionDisabled()
                .onSubmit(addTyped)
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
                .background(Theme.fill, in: Capsule())

            if query.count > 1 {
                Button(t.add(query), action: addTyped)
                    .buttonStyle(.second)
            }

            if !others.isEmpty {
                Text(t.reportLine(t.alsoWatched, others.map(t.display).joined(separator: ", ")))
                    .fontWeight(.semibold)
            }
        }
    }

    private func addTyped() {
        guard query.count > 1 else { return }
        onAdd(query, isIntolerance)
        typed = ""
    }
}

struct AddFoodSheet: View {
    let id: String
    let profileStore: ProfileStore
    let t: Labels
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let profile = profileStore.profiles.first { $0.id == id }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    FoodPicker(allergies: profile?.allergies ?? [], intolerances: profile?.intolerances ?? [], t: t) { food, isIntolerance in
                        profileStore.addFood(food, isIntolerance: isIntolerance, profileId: id)
                    } onRemove: { food, isIntolerance in
                        profileStore.removeFood(food, isIntolerance: isIntolerance, profileId: id)
                    }
                    Text(t.commonNote)
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                }
                .padding(20)
            }
            .background(Theme.background)
            .navigationTitle(t.addFood)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(t.done) { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }
}
