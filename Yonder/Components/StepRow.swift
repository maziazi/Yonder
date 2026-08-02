//
//  StepRow.swift
//  Yonder — Provenance
//
//  One pipeline row. Deliberately reused by Frame 4 (verification) and
//  Frame 8 (checkout) — the same motion pattern lets the user recognize
//  "the agent is working through sequential steps" without teaching it twice.
//

import SwiftUI

struct StepRow: View {
    let index: Int
    let title: String
    let symbol: String
    let state: StepState
    var evidence: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            statusGlyph

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.callout.weight(state == .running ? .semibold : .regular))
                    .foregroundStyle(state == .pending ? .secondary : .primary)

                if let evidence, state == .passed || state == .failed {
                    Text(evidence)
                        .font(.caption)
                        .foregroundStyle(state == .failed ? Brand.guardrail : .secondary)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: symbol)
                .font(.system(size: 15))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 6)
        .frame(minHeight: 44)
        .animation(.smooth(duration: 0.3), value: state)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(index): \(title), \(accessibilityState)")
    }

    @ViewBuilder
    private var statusGlyph: some View {
        Group {
            switch state {
            case .pending:
                Image(systemName: "circle.dotted")
                    .foregroundStyle(.tertiary)

            case .running:
                Image(systemName: "circle.dashed")
                    .foregroundStyle(Brand.seal)
                    .symbolEffect(.rotate, options: reduceMotion ? .nonRepeating : .repeating)

            case .passed:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Brand.verified)
                    .symbolEffect(.bounce, options: .nonRepeating, value: state)

            case .failed:
                // Not red: a raised hand = "blocked," not "error".
                Image(systemName: "hand.raised.circle.fill")
                    .foregroundStyle(Brand.guardrail)
                    .symbolEffect(.bounce, options: .nonRepeating, value: state)
            }
        }
        .font(.system(size: 22))
        .frame(width: 26, height: 26)
        .contentTransition(.symbolEffect(.replace.offUp))
    }

    private var accessibilityState: String {
        switch state {
        case .pending: "pending"
        case .running: "running"
        case .passed:  "passed"
        case .failed:  "blocked"
        }
    }
}

/// Thin progress bar under the nav bar — a replacement for STEPN's
/// "running counter," in a form that stays system-native.
struct PipelineProgressBar: View {
    let completed: Int
    let total: Int

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule()
                    .fill(Brand.sealFoil)
                    .frame(width: geo.size.width * fraction)
            }
        }
        .frame(height: 4)
        .animation(.bouncy(duration: 0.5), value: completed)
        .accessibilityLabel("Progress \(completed) of \(total) steps")
    }

    private var fraction: CGFloat {
        guard total > 0 else { return 0 }
        return CGFloat(completed) / CGFloat(total)
    }
}
