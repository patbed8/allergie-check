// VerdictView.swift — The answer for a scanned product: one large card, then the reasons for each person

import SwiftUI

/// Overall answer. The app never says that a product is safe: it only says what it found.
enum Verdict {
    case contains([String])
    case mayContain([String])
    case nothing
    case noIngredients
    case noProfile

    /// White text is readable on these colours, in light and dark mode.
    static let containsColor = Color(red: 0.77, green: 0.09, blue: 0.12)
    static let checkColor = Color(red: 0.60, green: 0.32, blue: 0)
    static let nothingColor = Color(red: 0.04, green: 0.37, blue: 0.45)

    init(results: [DetectionResult], hasProfiles: Bool, hasIngredients: Bool) {
        let contained = results.flatMap(\.contained).removingDuplicates()
        let traces = results.flatMap(\.traces).removingDuplicates()
        if !hasProfiles {
            self = .noProfile
        } else if !contained.isEmpty {
            self = .contains(contained)
        } else if !traces.isEmpty {
            self = .mayContain(traces)
        } else {
            self = hasIngredients ? .nothing : .noIngredients
        }
    }

    var color: Color {
        switch self {
        case .contains: Self.containsColor
        case .mayContain, .noIngredients: Self.checkColor
        case .nothing: Self.nothingColor
        case .noProfile: Color(.systemGray)
        }
    }

    /// Each answer has its own shape: the colour is never the only clue.
    var icon: String {
        switch self {
        case .contains: "exclamationmark.octagon.fill"
        case .mayContain, .noIngredients: "exclamationmark.triangle.fill"
        case .nothing: "magnifyingglass"
        case .noProfile: "person.fill.questionmark"
        }
    }

    func title(_ t: Labels) -> String {
        switch self {
        case .contains(let names): t.verdictContains(names.joined(separator: ", "))
        case .mayContain, .noIngredients: t.verdictCheck
        case .nothing: t.verdictNothing
        case .noProfile: t.verdictNoProfile
        }
    }

    func detail(_ t: Labels) -> String {
        switch self {
        case .contains, .nothing: t.scanAdvice
        case .mayContain(let names): t.mayContain(names.joined(separator: ", "))
        case .noIngredients: t.verdictNoIngredients
        case .noProfile: t.verdictNoProfileDetail
        }
    }
}

struct VerdictView: View {
    let verdict: Verdict
    let results: [DetectionResult]
    let profiles: [Profile]
    let ingredientsText: String
    let t: Labels
    let onOpenProfiles: () -> Void
    let onPhotograph: () -> Void

    private var ingredientsMissing: Bool { !hasIngredients(ingredientsText) }

    /// Dark grey rather than the system grey, for white text.
    private var cardColor: Color {
        if case .noProfile = verdict { return Color(red: 0.28, green: 0.28, blue: 0.31) }
        return verdict.color
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            card
            actions
            if !results.isEmpty { people }
        }
    }

    private var card: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: verdict.icon)
                .font(.title)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(verdict.title(t))
                    .font(.title.bold())
                Text(verdict.detail(t))
                    .font(.body)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardColor)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var actions: some View {
        if case .noProfile = verdict {
            Button(action: onOpenProfiles) {
                Label(t.openProfiles, systemImage: "person.2")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        } else if ingredientsMissing {
            // An alert can come from the declared allergens alone: the rest of the label is still unknown
            Button(action: onPhotograph) {
                Label(t.ocrBtn, systemImage: "doc.text.viewfinder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    // MARK: - Reasons for each person

    private var people: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(results) { result in
                VStack(alignment: .leading, spacing: 8) {
                    Text(result.profileName)
                        .font(.headline)
                    ForEach(reasons(for: result)) { reason in
                        reasonRow(reason)
                    }
                }
            }
            let others = profiles.filter { profile in !results.contains { $0.profileId == profile.id } }
            if ingredientsMissing || !others.isEmpty {
                Text(ingredientsMissing ? t.verdictNoIngredients
                     : t.nothingFor(others.map(\.name).joined(separator: ", ")))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private struct Reason: Identifiable {
        let id: String
        let title: String
        let detail: String
        let isTrace: Bool
    }

    private func reasons(for result: DetectionResult) -> [Reason] {
        guard let profile = profiles.first(where: { $0.id == result.profileId }) else { return [] }
        let fromAI = Set(result.aiOnlyAllergies + result.aiOnlyIntolerances)

        let contained = result.contained.removingDuplicates().map { entry in
            let words = evidenceWords(evidence(for: entry, profile: profile, in: ingredientsText).contained, in: ingredientsText)
            let source = fromAI.contains(entry) ? t.foundByAI : t.foundInRecord
            return Reason(id: "contains-" + entry, title: t.verdictContains(entry),
                          detail: words.isEmpty ? source : t.foundWords(words), isTrace: false)
        }
        let traces = result.traces.removingDuplicates().map { entry in
            let words = evidenceWords(evidence(for: entry, profile: profile, in: ingredientsText).traces, in: ingredientsText)
            return Reason(id: "traces-" + entry, title: t.mayContain(entry),
                          detail: words.isEmpty ? t.foundInRecord : t.foundWords(words), isTrace: true)
        }
        return contained + traces
    }

    private func reasonRow(_ reason: Reason) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: reason.isTrace ? "exclamationmark.triangle.fill" : "exclamationmark.octagon.fill")
                .foregroundStyle(reason.isTrace ? Color.orange : Color.red)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(reason.title)
                    .fontWeight(.semibold)
                Text(reason.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
