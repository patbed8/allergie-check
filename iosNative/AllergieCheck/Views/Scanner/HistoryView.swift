// HistoryView.swift — All the products checked in the last three months

import SwiftUI

struct HistoryRow: View {
    let scan: ScanResult
    let verdict: Verdict
    let t: Labels
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: verdict.style.icon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(verdict.style.color)
                    .frame(width: 40, height: 40)
                    .background(verdict.style.soft, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(scan.productName.isEmpty ? t.unknownProduct : scan.productName)
                        .fontWeight(.semibold)
                        .lineLimit(2)
                    Text("\(t.title(verdict)) · \(t.date(scan.scannedAt))")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct HistoryView: View {
    let profileStore: ProfileStore
    let history: ScanHistoryStore
    let t: Labels
    let onOpen: (ScanResult) -> Void

    @State private var search = ""
    /// Nil for all the chosen people.
    @State private var personId: String?
    @State private var editMode = EditMode.inactive
    @State private var choosingPeople = false
    @State private var lastDeleted: ScanResult?
    @State private var verdicts = VerdictCache()

    private var people: [Profile] {
        guard let personId else { return profileStore.checkedProfiles }
        return profileStore.activeProfiles.filter { $0.id == personId }
    }

    private var shown: [ScanResult] {
        let query = normalizeText(search.trimmingCharacters(in: .whitespaces))
        guard !query.isEmpty else { return history.scans }
        return history.scans.filter { normalizeText($0.productName).contains(query) }
    }

    var body: some View {
        List {
            if profileStore.activeProfiles.count > 1 {
                FlowLayout {
                    ChoiceChip(title: t.all, isOn: personId == nil) { personId = nil }
                    ForEach(profileStore.activeProfiles) { profile in
                        ChoiceChip(title: profile.name, isOn: personId == profile.id) { personId = profile.id }
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            Section {
                ForEach(shown) { scan in
                    HistoryRow(scan: scan, verdict: verdicts.verdict(for: scan, profiles: people), t: t) { onOpen(scan) }
                }
                .onDelete { offsets in
                    for scan in offsets.map({ shown[$0] }) {
                        history.remove(id: scan.id)
                        withAnimation { lastDeleted = scan }
                    }
                }
            } footer: {
                Text(shown.isEmpty ? t.historyNoMatch : t.historyNote)
            }
        }
        .environment(\.editMode, $editMode)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: t.historySearch)
        .navigationTitle(t.history)
        .toolbar {
            ChoosePeopleItem(profileStore: profileStore, t: t, isOpen: $choosingPeople)
            ToolbarItem(placement: .topBarTrailing) {
                if !history.scans.isEmpty {
                    Button(editMode.isEditing ? t.done : t.edit) {
                        withAnimation { editMode = editMode.isEditing ? .inactive : .active }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let lastDeleted { undoBar(lastDeleted) }
        }
    }

    private func undoBar(_ scan: ScanResult) -> some View {
        HStack {
            Text(t.deleted(scan.productName.isEmpty ? t.unknownProduct : scan.productName))
                .lineLimit(2)
            Spacer()
            Button(t.cancel) {
                history.restore(scan)
                withAnimation { lastDeleted = nil }
            }
            .fontWeight(.semibold)
            .frame(minHeight: 44)
        }
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .padding(.vertical, 4)
        .background(Theme.fill, in: RoundedRectangle(cornerRadius: 26))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .task(id: scan.id) {
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { withAnimation { lastDeleted = nil } }
        }
    }
}
