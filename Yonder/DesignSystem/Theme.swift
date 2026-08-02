import SwiftUI
import UIKit

/// Yonder's shared visual language — one warm palette carried across all
/// three screens (Intake warm/organic → Plan Preview premium/refined →
/// Execution calm/serene), each shifting slightly along the same spectrum.
/// See DESIGN_PROMPT.md Part 1. No purple/indigo, ever.
extension Color {
    init(light: Color, dark: Color) {
        self.init(uiColor: UIColor(dynamicProvider: { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        }))
    }

    /// Aged-paper parchment (light) / warm espresso-brown (dark). Never
    /// stark white, never pure/cold black.
    static let yonderBackground = Color(
        light: Color(red: 0.976, green: 0.961, blue: 0.925),
        dark: Color(red: 0.145, green: 0.114, blue: 0.094)
    )

    /// Card and sheet surface — one step lighter/darker than the background
    /// so cards read as raised paper, not a flat wash.
    static let yonderSurface = Color(
        light: Color(red: 0.996, green: 0.988, blue: 0.972),
        dark: Color(red: 0.212, green: 0.173, blue: 0.145)
    )

    /// Burnt terracotta / clay amber — the one accent, echoing Yogyakarta
    /// batik and clay tones. Reserved for the primary CTA, the spend-cap
    /// gauge, selection state, and success confirmations. Nowhere else.
    static let yonderAccent = Color(
        light: Color(red: 0.729, green: 0.412, blue: 0.204),
        dark: Color(red: 0.847, green: 0.529, blue: 0.310)
    )

    static let yonderTextPrimary = Color(
        light: Color(red: 0.157, green: 0.122, blue: 0.098),
        dark: Color(red: 0.973, green: 0.949, blue: 0.914)
    )

    static let yonderTextSecondary = Color(
        light: Color(red: 0.157, green: 0.122, blue: 0.098).opacity(0.58),
        dark: Color(red: 0.973, green: 0.949, blue: 0.914).opacity(0.62)
    )

    /// Restrained amber/red for refusal state. Functional only — used on
    /// text/icon, never as a background wash.
    static let yonderWarning = Color(
        light: Color(red: 0.675, green: 0.286, blue: 0.184),
        dark: Color(red: 0.882, green: 0.494, blue: 0.388)
    )

    /// Success confirmations — a deeper, calmer green than system default,
    /// kept out of the terracotta family so it never reads as "the accent."
    static let yonderSuccess = Color(
        light: Color(red: 0.290, green: 0.463, blue: 0.298),
        dark: Color(red: 0.522, green: 0.686, blue: 0.475)
    )

    static let yonderDivider = Color(
        light: Color(red: 0.157, green: 0.122, blue: 0.098).opacity(0.10),
        dark: Color(red: 0.973, green: 0.949, blue: 0.914).opacity(0.12)
    )
}

/// Fixed corner-radius system — no exceptions, no ad hoc values elsewhere.
enum YonderRadius {
    static let card: CGFloat = 16
    static let control: CGFloat = 12
    static let sheet: CGFloat = 20
}

enum YonderHaptics {
    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    static func notification(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }
}
