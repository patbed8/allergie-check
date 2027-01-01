// ReportButton.swift — "Signaler une erreur": everything is written here, the email is then ready to send

import SwiftUI
import MessageUI

struct ReportButton: View {
    let flow: ScanFlow
    let product: OFFProduct
    let results: [DetectionResult]
    let verdict: Verdict
    let t: Labels

    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            Image(systemName: "flag")
        }
        .accessibilityLabel(t.report)
        .sheet(isPresented: $isOpen) {
            ReportForm(barcode: flow.barcode, isLabel: flow.source == .ocr, product: product,
                       results: results, verdict: verdict, t: t)
        }
    }
}

private struct ReportForm: View {
    let barcode: String
    let isLabel: Bool
    let product: OFFProduct
    let results: [DetectionResult]
    let verdict: Verdict
    let t: Labels

    @State private var reason: ErrorReport.Reason?
    @State private var missedFood = ""
    @State private var comment = ""
    @State private var email: ErrorReport?
    @State private var hasNoMail = false
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    private var report: ErrorReport? {
        guard let reason else { return nil }
        if reason == .missedAllergen && missedFood.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
        return ErrorReport(reason: reason, product: product, barcode: barcode, isLabel: isLabel, results: results,
                           verdict: verdict, missedFood: missedFood, comment: comment, t: t)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(t.reportQuestion) {
                    ForEach(ErrorReport.Reason.allCases, id: \.self) { choice in
                        reasonRow(choice)
                    }
                }
                if reason == .missedAllergen {
                    Section(t.reportMissedQuestion) {
                        TextField(t.reportMissedExample, text: $missedFood)
                    }
                }
                if reason == .wrongProduct, !isLabel,
                   let url = URL(string: "https://world.openfoodfacts.org/product/\(barcode)") {
                    Section {
                        Button(t.openRecord) { openURL(url) }
                    }
                }
                Section(t.reportCommentQuestion) {
                    TextField(t.reportComment, text: $comment, axis: .vertical)
                        .lineLimit(3...8)
                }
                if let report {
                    Section {
                        DisclosureGroup(t.reportPreview) {
                            Text(report.body)
                                .font(.footnote)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } footer: {
                        Text(t.reportText)
                    }
                }
                Section {
                    Button { if let report { open(report) } } label: { Label(t.reportOpenMail, systemImage: "envelope") }
                        .buttonStyle(.main)
                        .disabled(report == nil)
                        .opacity(report == nil ? 0.4 : 1)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }
            .navigationTitle(t.report)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(t.cancel) { dismiss() }
                }
            }
        }
        // A swipe must not erase what was written
        .interactiveDismissDisabled(!comment.isEmpty || !missedFood.isEmpty)
        .sheet(item: $email) { email in
            MailComposer(report: email) { wasSent in
                self.email = nil
                if wasSent { dismiss() }
            }
            .ignoresSafeArea()
        }
        .alert(t.noMailTitle, isPresented: $hasNoMail) {
            Button(t.close, role: .cancel) {}
        } message: {
            Text(t.noMailText)
        }
    }

    private func reasonRow(_ choice: ErrorReport.Reason) -> some View {
        Button { reason = choice } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.reportReason(choice))
                        .fontWeight(.semibold)
                    Text(t.reportReasonDetail(choice))
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: reason == choice ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(reason == choice ? Theme.accent : Theme.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(reason == choice ? .isSelected : [])
    }

    private func open(_ report: ErrorReport) {
        if MFMailComposeViewController.canSendMail() {
            email = report
        } else if let url = report.mailto {
            openURL(url) { accepted in
                if !accepted { hasNoMail = true }
            }
        } else {
            hasNoMail = true
        }
    }
}

private struct MailComposer: UIViewControllerRepresentable {
    let report: ErrorReport
    /// True when the email was handed to Mail.
    let onClose: @MainActor (Bool) -> Void

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let composer = MFMailComposeViewController()
        composer.setToRecipients([ErrorReport.address])
        composer.setSubject(report.subject)
        composer.setMessageBody(report.body, isHTML: false)
        composer.mailComposeDelegate = context.coordinator
        return composer
    }

    func updateUIViewController(_ composer: MFMailComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(close: onClose) }

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        private let close: @MainActor (Bool) -> Void

        init(close: @escaping @MainActor (Bool) -> Void) { self.close = close }

        func mailComposeController(_ controller: MFMailComposeViewController,
                                   didFinishWith result: MFMailComposeResult, error: Error?) {
            let close = close, wasSent = result == .sent
            Task { @MainActor in close(wasSent) }
        }
    }
}
