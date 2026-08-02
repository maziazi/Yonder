//
//  Haptics.swift
//  Yonder — Provenance
//
//  Haptics stand in for a STEPN-style "particle burst," in a more native
//  form. Invisible in a screenshot, but this is what makes the app feel expensive.
//

import UIKit

enum Haptics {

    /// A single verification step changes state.
    static func stepAdvance() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
    }

    /// The seal lands / a transaction completes.
    static func stamp() {
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        generator.impactOccurred(intensity: 1.0)
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// The guardrail blocks a transaction. `.warning`, not `.error` —
    /// the system worked as designed, it didn't fail.
    static func guardrailStop() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
