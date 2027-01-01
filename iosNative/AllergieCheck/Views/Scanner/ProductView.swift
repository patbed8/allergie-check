// ProductView.swift — The answer for a product, the words that explain it, then each person

import SwiftUI

struct ProductView: View {
    let flow: ScanFlow
    let profileStore: ProfileStore
    let t: Labels
    let onScan: () -> Void
    let onPhotographLabel: () -> Void
    let onOpenFamily: () -> Void

    @State private var choosingPeople = false
    @State private var photographing = false
    @State private var choosingOverCamera = false

    var body: some View {
        Group {
            switch flow.phase {
            case .loading(let isLabel):
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text(isLabel ? t.loadingLabel : t.loadingProduct)
                        .foregroundStyle(Theme.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let failure):
                failureView(failure)
            case .product:
                if let product = flow.product { productPage(product) }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ChoosePeopleItem(profileStore: profileStore, t: t, isOpen: $choosingPeople)
        }
        .fullScreenCover(isPresented: $photographing) {
            labelCover
        }
    }

    // MARK: - Product

    private func productPage(_ product: OFFProduct) -> some View {
        let people = profileStore.checkedProfiles
        let results = checkProduct(product, aiFound: flow.aiFound, profiles: people)
        let text = product.ingredientsText ?? ""
        let isComplete = hasIngredients(text)
        let verdict = Verdict(results: results, hasProfiles: !people.isEmpty, hasIngredients: isComplete)
        let name = product.displayName.isEmpty ? t.unknownProduct : product.displayName

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(verdict, name: name, isMissing: !isComplete)

                if let failure = flow.photoFailure {
                    Label(message(failure).title + ". " + message(failure).text, systemImage: "exclamationmark.triangle")
                        .font(.subheadline)
                        .foregroundStyle(Theme.red)
                        .padding(.horizontal, 4)
                }

                declaredAllergens(product)

                if isComplete {
                    IngredientsCard(text: text, marks: labelMarks(in: text, results: results, profiles: people), t: t)
                }

                if !people.isEmpty {
                    PeopleCard(people: people, allProfiles: profileStore.profiles, results: results,
                               text: text, isComplete: isComplete, t: t)
                }

                labelDetails

                Text(t.alwaysRead)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(16)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ReportButton(flow: flow, product: product, results: results, verdict: verdict, t: t)
            }
        }
    }

    private func header(_ verdict: Verdict, name: String, isMissing: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: verdict.style.icon)
                    .accessibilityHidden(true)
                Text(t.title(verdict))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.title.bold())
            .foregroundStyle(verdict.style.color)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            Text(name)
                .font(.headline)

            if let detail = t.detail(verdict) ?? (isMissing ? t.ingredientsMissing : nil) {
                Text(detail)
            }

            if verdict == .noProfile {
                if profileStore.activeProfiles.isEmpty {
                    Button(action: onOpenFamily) { Label(t.addFood, systemImage: "person.2") }
                        .buttonStyle(.main)
                } else {
                    Button { choosingPeople = true } label: { Label(t.choosePeople, systemImage: "person.2") }
                        .buttonStyle(.main)
                }
            }
            if isMissing {
                Button { photographing = true } label: { Label(t.photographLabel, systemImage: "doc.text.viewfinder") }
                    .buttonStyle(.main)
            }
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private func declaredAllergens(_ product: OFFProduct) -> some View {
        let tags = (product.allergensTags ?? []).map { tag in
            tag.replacingOccurrences(of: "^[a-z]{2}:", with: "", options: .regularExpression)
                .replacingOccurrences(of: "-", with: " ")
        }
        if !tags.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(t.declaredAllergens)
                    .font(.subheadline.weight(.semibold))
                Text(tags.joined(separator: ", "))
            }
            .card()
        }
    }

    @ViewBuilder
    private var labelDetails: some View {
        if let text = flow.labelText {
            DisclosureGroup(t.labelText) {
                Text(text)
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
            }
            .card()
        }
        if let photo = flow.labelPhoto {
            DisclosureGroup(t.labelPhoto) {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.top, 8)
                    .accessibilityLabel(t.labelPhoto)
            }
            .card()
        }
    }

    // MARK: - Failure

    private func message(_ failure: ScanFlow.Failure) -> (title: String, text: String) {
        switch failure {
        case .notFound: (t.notFoundTitle, t.notFoundText)
        case .network: (t.networkTitle, t.networkText)
        case .noText: (t.noTextTitle, t.noTextText)
        case .unreadable: (t.unreadableTitle, t.unreadableText)
        }
    }

    private func failureView(_ failure: ScanFlow.Failure) -> some View {
        let message = message(failure)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(message.title)
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(message.text)
                    .padding(.bottom, 8)
                if failure == .network {
                    Button { flow.scan(flow.barcode) } label: { Label(t.retry, systemImage: "arrow.clockwise") }
                        .buttonStyle(.main)
                }
                Button(action: onPhotographLabel) { Label(t.photographLabel, systemImage: "doc.text.viewfinder") }
                    .buttonStyle(MainButtonStyle(isSecondary: failure == .network))
                Button(action: onScan) { Label(t.scanAnother, systemImage: "barcode.viewfinder") }
                    .buttonStyle(.second)
            }
            .padding(.horizontal, 24)
            .padding(.top, 72)
        }
    }

    // MARK: - Label of a product without ingredients

    private var labelCover: some View {
        LabelCamera(t: t, isActive: photographing && !choosingOverCamera, torchOn: false) { photo in
            photographing = false
            flow.complete(with: photo)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .overlay(alignment: .topLeading) {
            HStack {
                Button { photographing = false } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .overCamera()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.cancel)
                ChoosePeopleButton(profileStore: profileStore, t: t, isOverCamera: true, isOpen: $choosingOverCamera)
            }
            .padding(16)
        }
    }
}

// MARK: - Ingredients

/// The ingredients on paper: a tap on a highlighted word opens its explanation.
private struct IngredientsCard: View {
    let text: String
    let marks: [LabelMark]
    let t: Labels

    private struct Selection: Identifiable {
        let id: Int
    }

    @State private var selection: Selection?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(t.ingredients)
                .font(.subheadline.bold())
                .accessibilityAddTraits(.isHeader)
            Text(highlighted)
                .font(.title3)
                .lineSpacing(8)
                .tint(Color.primary)
                .environment(\.openURL, OpenURLAction { url in
                    guard let index = MarkLink.index(of: url) else { return .systemAction }
                    selection = Selection(id: index)
                    return .handled
                })
            if !marks.isEmpty {
                Text(t.tapWords)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.paper, in: RoundedRectangle(cornerRadius: 14))
        // A sheet is always in sight, even when the list of ingredients is longer than the screen
        .sheet(item: $selection) { selection in
            if marks.indices.contains(selection.id) {
                MarkSheet(word: t.display(text[marks[selection.id].range].lowercased()), mark: marks[selection.id], t: t)
            }
        }
    }

    private var highlighted: AttributedString {
        var result = AttributedString()
        var position = text.startIndex
        for (index, mark) in marks.enumerated() {
            result += AttributedString(String(text[position..<mark.range.lowerBound]))
            var word = AttributedString(String(text[mark.range]))
            word.backgroundColor = mark.isTrace ? Theme.markYellow : Theme.markRed
            word.foregroundColor = Color.primary
            word.font = .title3.bold()
            word.link = MarkLink.url(for: index)
            result += word
            position = mark.range.upperBound
        }
        result += AttributedString(String(text[position...]))
        return result
    }
}

/// Why a word is highlighted.
private struct MarkSheet: View {
    let word: String
    let mark: LabelMark
    let t: Labels
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    StatusChip(title: mark.isTrace ? t.toCheck : t.contains, style: mark.isTrace ? .check : .contains)
                    Text(t.watchedFor(mark))
                        .font(.title3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .navigationTitle(word)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(t.done) { dismiss() }
                }
            }
        }
        .presentationDetents([.height(240), .medium])
    }
}

// MARK: - People

/// People with an alert get the reasons; the others share one line.

private struct PeopleCard: View {
    let people: [Profile]
    let allProfiles: [Profile]
    let results: [DetectionResult]
    let text: String
    let isComplete: Bool
    let t: Labels

    var body: some View {
        let alerts = results.filter { result in people.contains { $0.id == result.profileId } }
        let others = people.filter { person in !alerts.contains { $0.profileId == person.id } }

        VStack(alignment: .leading, spacing: 14) {
            ForEach(alerts) { result in
                if let profile = people.first(where: { $0.id == result.profileId }) {
                    if result.id != alerts.first?.id { Divider() }
                    row(profile, result)
                }
            }
            if !others.isEmpty {
                if !alerts.isEmpty { Divider() }
                line(others)
            }
        }
        .card()
    }

    private func line(_ others: [Profile]) -> some View {
        // Without the ingredients, silence would look like a good answer
        let style: VerdictStyle = isComplete ? .nothing : .unknown
        return Label {
            Text(t.reportLine(isComplete ? t.nothingDetected : t.notChecked, others.map(\.name).joined(separator: ", ")))
        } icon: {
            Image(systemName: style.icon)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(style.color)
    }

    private func row(_ profile: Profile, _ result: DetectionResult) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Avatar(profile: profile, index: allProfiles.firstIndex { $0.id == profile.id } ?? 0)
            VStack(alignment: .leading, spacing: 6) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text(profile.name).font(.headline)
                        Spacer(minLength: 8)
                        chip(result)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(profile.name).font(.headline)
                        chip(result)
                    }
                }
                ForEach(reasons(profile, result), id: \.self) { reason in
                    Text(reason)
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func chip(_ result: DetectionResult) -> StatusChip {
        result.contained.isEmpty ? StatusChip(title: t.toCheck, style: .check)
            : StatusChip(title: t.contains, style: .contains)
    }

    private func reasons(_ profile: Profile, _ result: DetectionResult) -> [String] {
        let fromAI = Set(result.aiOnlyAllergies + result.aiOnlyIntolerances)
        let contained = result.contained.removingDuplicates().map { food in
            let words = evidenceWords(evidence(for: food, profile: profile, in: text).contained, in: text)
            return t.reason(food, words: words.isEmpty ? [fromAI.contains(food) ? t.foundByAI : t.foundInRecord] : words)
        }
        let traces = result.traces.removingDuplicates().map { food in
            t.traceReason(food, words: evidenceWords(evidence(for: food, profile: profile, in: text).traces, in: text))
        }
        return contained + traces
    }
}
