// ReportButton.swift — "Signaler une erreur": an email the person reviews and sends

import SwiftUI
import MessageUI

struct ReportButton: View {
    let flow: ScanFlow
    let product: OFFProduct
    let results: [DetectionResult]
    let verdict: Verdict
    let t: Labels

    @State private var choosingReason = false
    @State private var report: ErrorReport?
    @State private var hasNoMail = false
    @Environment(\.openURL) private var openURL

    private var isLabel: Bool { flow.source == .ocr }

    var body: some View {
        Button { choosingReason = true } label: {
            Image(systemName: "flag")
        }
        .accessibilityLabel(t.report)
        .confirmationDialog(t.report, isPresented: $choosingReason, titleVisibility: .visible) {
            ForEach(ErrorReport.Reason.allCases, id: \.self) { reason in
                Button(t.reportReason(reason)) { write(reason) }
            }
            if !isLabel, let url = URL(string: "https://world.openfoodfacts.org/product/\(flow.barcode)") {
                Button(t.openRecord) { openURL(url) }
            }
            Button(t.cancel, role: .cancel) {}
        } message: {
            Text(t.reportText)
        }
        .sheet(item: $report) { report in
            MailComposer(report: report)
                .ignoresSafeArea()
        }
        .alert(t.noMailTitle, isPresented: $hasNoMail) {
            Button(t.close, role: .cancel) {}
        } message: {
            Text(t.noMailText)
        }
    }

    private func write(_ reason: ErrorReport.Reason) {
        let email = ErrorReport(reason: reason, product: product, barcode: flow.barcode, isLabel: isLabel,
                                results: results, verdict: verdict, t: t)
        if MFMailComposeViewController.canSendMail() {
            report = email
        } else if let url = email.mailto {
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
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let composer = MFMailComposeViewController()
        composer.setToRecipients([ErrorReport.address])
        composer.setSubject(report.subject)
        composer.setMessageBody(report.body, isHTML: false)
        composer.mailComposeDelegate = context.coordinator
        return composer
    }

    func updateUIViewController(_ composer: MFMailComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator { dismiss() } }

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        private let close: @MainActor () -> Void

        init(close: @escaping @MainActor () -> Void) { self.close = close }

        func mailComposeController(_ controller: MFMailComposeViewController,
                                   didFinishWith result: MFMailComposeResult, error: Error?) {
            let close = close
            Task { @MainActor in close() }
        }
    }
}
