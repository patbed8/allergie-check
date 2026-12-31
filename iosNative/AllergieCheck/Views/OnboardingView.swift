// OnboardingView.swift — First launch: what the app does, the first person, and the camera

import SwiftUI

struct OnboardingView: View {
    let t: Labels
    let onFinish: (_ name: String, _ allergies: [String], _ intolerances: [String]) -> Void

    @State private var step = 0
    @State private var name = ""
    @State private var allergies: [String] = []
    @State private var intolerances: [String] = []

    private let steps = 4

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    page
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .id(step)
            .scrollDismissesKeyboard(.interactively)
            Button(step == 0 ? t.start : t.next, action: next)
                .buttonStyle(.main)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
        .background(Theme.background.ignoresSafeArea())
    }

    private var header: some View {
        ZStack {
            HStack(spacing: 6) {
                ForEach(0..<steps, id: \.self) { index in
                    Capsule()
                        .fill(index == step ? Theme.accent : Theme.secondary.opacity(0.4))
                        .frame(width: index == step ? 22 : 8, height: 8)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(t.step(step + 1, of: steps))
            HStack {
                if step > 0 {
                    Button { withAnimation { step -= 1 } } label: {
                        Image(systemName: "chevron.left")
                            .font(.body.weight(.semibold))
                            .frame(width: 44, height: 44)
                            .background(Theme.card, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t.back)
                }
                Spacer()
            }
        }
        .frame(minHeight: 44)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var page: some View {
        switch step {
        case 0:
            title(t.welcomeTitle, t.welcomeText)
            VStack(alignment: .leading, spacing: 18) {
                point("barcode.viewfinder", t.welcomeScan, t.welcomeScanText)
                point("person.2", t.welcomePeople, t.welcomePeopleText)
                point("doc.text", t.welcomeRead, t.welcomeReadText)
            }
            .card()
        case 1:
            title(t.whoTitle, t.whoText)
            TextField(t.firstName, text: $name)
                .textInputAutocapitalization(.words)
                .submitLabel(.continue)
                .onSubmit(next)
                .padding(.horizontal, 16)
                .frame(minHeight: 50)
                .background(Theme.fill, in: Capsule())
            Text(t.whoNote)
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
        case 2:
            title(t.avoidTitle, t.avoidText)
            FoodPicker(allergies: allergies, intolerances: intolerances, t: t, onAdd: add, onRemove: remove)
        default:
            title(t.cameraTitle, t.cameraText)
            point("camera", t.cameraAsk, t.cameraAskText)
                .card()
        }
    }

    private func title(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text(text)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func point(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Theme.accent)
                .frame(width: 44, height: 44)
                .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 14))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .fontWeight(.semibold)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Actions

    private func next() {
        guard step == steps - 1 else {
            withAnimation { step += 1 }
            return
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        onFinish(trimmed.isEmpty ? t.defaultName : trimmed, allergies, intolerances)
    }

    private func add(_ food: String, isIntolerance: Bool) {
        let name = food.lowercased()
        guard !(allergies + intolerances).contains(name) else { return }
        if isIntolerance { intolerances.append(name) } else { allergies.append(name) }
    }

    private func remove(_ food: String, isIntolerance: Bool) {
        if isIntolerance { intolerances.removeAll { $0 == food } } else { allergies.removeAll { $0 == food } }
    }
}
