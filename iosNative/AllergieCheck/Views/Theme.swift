// Theme.swift — Colours and shared pieces of the interface

import SwiftUI

enum Theme {
    static let accent = dynamic(0x0A56D6, 0x8DB8FF)
    static let accentSoft = dynamic(0xE3ECFD, 0x12264A)
    static let onAccent = dynamic(0xFFFFFF, 0x06142E)
    static let background = Color(.systemGroupedBackground)
    static let card = Color(.secondarySystemGroupedBackground)
    static let secondary = dynamic(0x5C5C63, 0xA8A8B0)
    static let fill = dynamic(0xE6E6EC, 0x2C2C2E)
    static let paper = dynamic(0xFFFDF5, 0x26241D)
    static let red = dynamic(0xA8121A, 0xFF9A95)
    static let redSoft = dynamic(0xFCE6E6, 0x3B1416)
    static let orange = dynamic(0x7E4300, 0xFFBE66)
    static let orangeSoft = dynamic(0xFFEED6, 0x372400)
    static let teal = dynamic(0x0B5E73, 0x86D6E8)
    static let tealSoft = dynamic(0xE0F1F5, 0x0B2E37)
    static let markRed = dynamic(0xFFC9C7, 0x7A1E22)
    static let markYellow = dynamic(0xFFE27A, 0x6B5200)

    /// White text is readable on each of them.
    private static let people = [0xA23B72, 0x2F6F4F, 0x3A5BA0, 0x8A5A00, 0x7A3E9D, 0x1F6E7A].map { Color(uiColor: UIColor(hex: $0)) }

    static func person(_ index: Int) -> Color { people[index % people.count] }

    private static func dynamic(_ light: Int, _ dark: Int) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

private extension UIColor {
    convenience init(hex: Int) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

// MARK: - Verdict

/// How an answer looks. Each one has its own shape: the colour is never the only clue.
struct VerdictStyle {
    let icon: String
    let color: Color
    let soft: Color

    static let contains = VerdictStyle(icon: "exclamationmark.octagon", color: Theme.red, soft: Theme.redSoft)
    static let check = VerdictStyle(icon: "exclamationmark.triangle", color: Theme.orange, soft: Theme.orangeSoft)
    static let nothing = VerdictStyle(icon: "magnifyingglass", color: Theme.teal, soft: Theme.tealSoft)
    static let unknown = VerdictStyle(icon: "questionmark.circle", color: Theme.secondary, soft: Theme.fill)
}

extension Verdict {
    var style: VerdictStyle {
        switch self {
        case .contains: .contains
        case .mayContain, .noIngredients: .check
        case .nothing: .nothing
        case .noProfile: .unknown
        }
    }
}

// MARK: - Buttons

struct MainButtonStyle: ButtonStyle {
    var isSecondary = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(isSecondary ? Color.primary : Theme.onAccent)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(isSecondary ? Theme.fill : Theme.accent, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension ButtonStyle where Self == MainButtonStyle {
    static var main: MainButtonStyle { MainButtonStyle() }
    static var second: MainButtonStyle { MainButtonStyle(isSecondary: true) }
}

/// A button that stays pressed when it is selected.
struct ChoiceChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.callout.weight(.semibold))
                .foregroundStyle(isOn ? Theme.onAccent : Color.primary)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(isOn ? Theme.accent : Theme.fill, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - Cards and people

extension View {
    func card(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 24))
    }

    /// Readable over any camera image.
    func overCamera() -> some View {
        self
            .foregroundStyle(.white)
            .background(.black.opacity(0.6), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
    }
}

/// The photo of a person, or the first letter of the name.
struct Avatar: View {
    let profile: Profile
    let index: Int
    @ScaledMetric var size: CGFloat = 40

    var body: some View {
        Group {
            if let photo = PhotoStore.shared.photo(of: profile.id) {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                Text(profile.name.prefix(1).uppercased())
                    .font(.system(size: size * 0.45, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(Theme.person(index), in: Circle())
            }
        }
        .accessibilityHidden(true)
    }
}

/// Small coloured label: "Contient", "À vérifier"…
struct StatusChip: View {
    let title: String
    let style: VerdictStyle

    var body: some View {
        Label(title, systemImage: style.icon)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(style.color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(style.soft, in: Capsule())
            .fixedSize()
    }
}

// MARK: - Flow Layout

/// Puts chips on as many lines as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(ProposedViewSize(bounds.size), subviews)
        for (index, position) in result.positions.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y),
                                  proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    private func arrange(_ proposal: ProposedViewSize, _ subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, width: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            positions.append(CGPoint(x: x, y: y))
            rowHeight = max(rowHeight, size.height)
            width = max(width, x + size.width)
            x += size.width + spacing
        }
        return (CGSize(width: proposal.width ?? width, height: y + rowHeight), positions)
    }
}
