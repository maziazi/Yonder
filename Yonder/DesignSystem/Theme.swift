//
//  Theme.swift
//  Yonder — Provenance
//
//  Design direction: "Slab & Seal" — premium/refined, dark-first.
//  Palette derived from the subject (graded collectible cards): an
//  authentication-seal gold over a warm neutral base. Deliberately
//  NOT indigo/purple.
//

import SwiftUI
import UIKit

enum Brand {

    // MARK: - Warna

    /// Single brand accent. Used for: agent activity, progress,
    /// primary CTAs, and the seal motif. Deliberately darkened in
    /// light mode so text contrast on white stays >= 4.5:1.
    static let seal = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.99, green: 0.75, blue: 0.29, alpha: 1)   // #FDBF4A
            : UIColor(red: 0.66, green: 0.42, blue: 0.02, alpha: 1)   // #A86B05
    })

    /// Saturated version for graphic fills (not text) — doesn't need
    /// to pass text contrast since it's always paired with a separate label.
    static let sealSolid = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.96, green: 0.70, blue: 0.22, alpha: 1)
            : UIColor(red: 0.85, green: 0.58, blue: 0.08, alpha: 1)
    })

    /// Foil gradient for the seal surface.
    static var sealFoil: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 1.00, green: 0.85, blue: 0.52),
                Color(red: 0.93, green: 0.65, blue: 0.16),
                Color(red: 0.75, green: 0.46, blue: 0.05)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// FAILED-screen color. Deliberately steel-blue, not alarm-red —
    /// framed as "protecting you," not "you did something wrong."
    static let guardrail = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.45, green: 0.62, blue: 0.80, alpha: 1)
            : UIColor(red: 0.20, green: 0.36, blue: 0.55, alpha: 1)
    })

    /// Only for per-step ticks. Deliberately NOT used as the success
    /// hero color — that's the gold seal, so it doesn't read as a generic success screen.
    static let verified = Color.green

    // MARK: - Bentuk

    static let cardRadius: CGFloat = 16
    static let slabRadius: CGFloat = 20
    static let chipRadius: CGFloat = 10

    // MARK: - Ritme spasi

    static let gutter: CGFloat = 20
    static let stackGap: CGFloat = 14

    // MARK: - Latar energetic

    /// Dark base with a warm tint (not the default neutral iOS gray) —
    /// this is what distinguishes "calm" from "bare like the Settings app".
    static let backgroundBase = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.055, green: 0.045, blue: 0.035, alpha: 1)
            : UIColor(red: 0.975, green: 0.965, blue: 0.945, alpha: 1)
    })

    /// Card/section surface above `backgroundBase` — slightly lighter than
    /// the base for a layered feel, instead of the generic system
    /// `.background.secondary`.
    static let surface = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.115, green: 0.100, blue: 0.085, alpha: 1)
            : UIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1)
    })
}

/// Themed background for every `List` screen — a warm vignette plus a
/// gold pulse from the top, replacing the flat system background that
/// makes an app feel like stock iOS Settings.
struct EnergeticBackground: View {
    var accent: Color = Brand.sealSolid

    var body: some View {
        ZStack {
            Brand.backgroundBase

            RadialGradient(
                colors: [accent.opacity(0.16), .clear],
                center: .top,
                startRadius: 0,
                endRadius: 460
            )
            .blendMode(.plusLighter)

            LinearGradient(
                colors: [.clear, .black.opacity(0.22)],
                startPoint: .center,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Swap the plain `List`/`Form` background for `EnergeticBackground`.
    /// Apply at the root of each List-based screen, not inside a row.
    func energeticSurface(accent: Color = Brand.sealSolid) -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(EnergeticBackground(accent: accent))
    }
}

// MARK: - USD formatting

extension Int {
    /// "$4,200" — no decimals, matches how collectible card prices are usually quoted.
    var usd: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: "en_US")
        formatter.currencyCode = "USD"
        formatter.currencySymbol = "$"
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: self)) ?? "$\(self)"
    }
}

extension Date {
    /// "4 seconds ago" — proof of real polling on the Dashboard.
    func elapsedLabel(since now: Date = .now) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(self)))
        if seconds < 60 { return "\(seconds)s ago" }
        if seconds < 3600 { return "\(seconds / 60)m ago" }
        return self.formatted(date: .abbreviated, time: .shortened)
    }
}
