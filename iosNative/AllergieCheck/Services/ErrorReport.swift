// ErrorReport.swift — The email a person can send when a result is wrong

import Foundation

struct ErrorReport: Identifiable {
    enum Reason: CaseIterable {
        case falseAlert, missedAllergen, wrongProduct
    }

    static let address = "bedard_dev@icloud.com"

    let id = UUID()
    let subject: String
    let body: String

    /// The app never adds the names of the people to the email.
    init(reason: Reason, product: OFFProduct, barcode: String, isLabel: Bool,
         results: [DetectionResult], verdict: Verdict, missedFood: String = "", comment: String = "", t: Labels) {
        subject = "Allergie Check : " + t.reportReason(reason).lowercased()

        var lines = [t.reportLine(t.reportReasonLabel, t.reportReason(reason)),
                     t.reportLine(t.reportProduct, product.displayName.isEmpty ? t.unknownProduct : product.displayName)]
        if !isLabel { lines.append(t.reportLine(t.barcodeTab, barcode)) }
        lines += ["", t.reportLine(t.reportResult, t.title(verdict))]

        if reason == .missedAllergen {
            lines.append(t.reportLine(t.reportMissed, missedFood.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        let foods = results.flatMap { $0.contained + $0.traces }.removingDuplicates()
        if !foods.isEmpty { lines.append(t.reportLine(t.reportFoods, foods.joined(separator: ", "))) }

        let ingredients = product.ingredientsText ?? ""
        lines += ["", t.reportLine(t.ingredients, ""), ingredients.isEmpty ? t.unavailable : ingredients]
        let written = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        if !written.isEmpty { lines += ["", t.reportLine(t.reportComment, ""), written] }
        body = lines.joined(separator: "\n")
    }

    /// For the phones where Mail is not set up.
    var mailto: URL? {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = Self.address
        parts.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
        // URLComponents leaves "+" as is, and some mail apps read it as a space
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return parts.url
    }
}
