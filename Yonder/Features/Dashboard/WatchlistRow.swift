//
//  WatchlistRow.swift
//  Yonder — Provenance
//
//  Dense list row: real card thumbnail + name + criteria + status + proof
//  of polling. The thumbnail only becomes available once a listing is
//  found (needs an API search) — before that, a status glyph fills the spot.
//

import SwiftUI

struct WatchlistRow: View {
    let watchlist: Watchlist
    var art: PokemonCardArt?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            leading

            VStack(alignment: .leading, spacing: 4) {
                Text(watchlist.cardName)
                    .font(.body.weight(.semibold))
                    .lineLimit(2)

                Text("\(watchlist.minimumGrade.label)+ · max \(watchlist.maximumPrice.usd)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                statusLine
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Leading: thumbnail if available, glyph if not

    @ViewBuilder
    private var leading: some View {
        if let art, watchlist.status != .monitoring {
            ZStack(alignment: .bottomTrailing) {
                AsyncImage(url: art.imageURLSmall) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: .fill)
                    default:
                        Color.black.opacity(0.15)
                    }
                }
                .frame(width: 36, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(.white.opacity(0.16), lineWidth: 0.5)
                }

                statusBadge
                    .offset(x: 6, y: 6)
            }
            .frame(width: 42, height: 56, alignment: .topLeading)
        } else {
            statusGlyph
                .frame(width: 22)
                .padding(.top, 2)
        }
    }

    private var statusBadge: some View {
        Circle()
            .fill(badgeColor)
            .frame(width: 16, height: 16)
            .overlay {
                Image(systemName: badgeSymbol)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.black.opacity(0.75))
            }
            .overlay {
                Circle().strokeBorder(Brand.backgroundBase, lineWidth: 2)
            }
    }

    private var badgeColor: Color {
        watchlist.status == .blocked ? Brand.guardrail : Brand.sealSolid
    }

    private var badgeSymbol: String {
        switch watchlist.status {
        case .blocked: "hand.raised.fill"
        case .completed: "checkmark"
        case .awaitingReview: "checkmark.seal.fill"
        default: "dot.radiowaves.left.and.right"
        }
    }

    @ViewBuilder
    private var statusGlyph: some View {
        switch watchlist.status {
        case .monitoring:
            PulsingDot(isActive: true)
        case .listingFound, .verifying:
            Image(systemName: "dot.radiowaves.left.and.right")
                .foregroundStyle(Brand.seal)
                .symbolEffect(.variableColor.iterative, options: .repeating)
        case .awaitingReview:
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(Brand.seal)
                .symbolEffect(.bounce, options: .nonRepeating)
        case .completed:
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(Brand.seal)
        case .blocked:
            Image(systemName: "hand.raised.fill")
                .foregroundStyle(Brand.guardrail)
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        switch watchlist.status {
        case .monitoring:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text("Monitoring — checked \(watchlist.lastCheckedAt.elapsedLabel(since: context.date))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        case .listingFound, .verifying:
            Text(watchlist.status.label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(Brand.seal)
        case .awaitingReview:
            Text("Verification passed — tap to review")
                .font(.caption2.weight(.medium))
                .foregroundStyle(Brand.seal)
        case .completed:
            Text("Transaction completed")
                .font(.caption2.weight(.medium))
                .foregroundStyle(Brand.seal)
        case .blocked:
            Text("Blocked — no payment made")
                .font(.caption2.weight(.medium))
                .foregroundStyle(Brand.guardrail)
        }
    }
}

/// Watchlist history row — unlike `WatchlistRow`'s small status-glyph
/// treatment for still-active items, a history entry already has a verdict
/// worth seeing at a glance: bigger art, and a pass/blocked chip instead of
/// a tiny corner badge. The point of a history log is to not have to tap
/// into every row just to find out what happened.
struct VerificationHistoryRow: View {
    let watchlist: Watchlist
    let report: VerificationReport?
    var art: PokemonCardArt?
    /// Whether there's a finished report to open — controls the trailing
    /// chevron. A still-monitoring card has nothing to tap into yet.
    var isTappable: Bool = true

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            thumbnail

            VStack(alignment: .leading, spacing: 4) {
                Text(watchlist.cardName)
                    .font(.body.weight(.semibold))
                    .lineLimit(2)
                    .foregroundStyle(.primary)

                if let report {
                    Text("PSA \(report.listing.grade) · cert #\(report.listing.certificateNumber)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("\(watchlist.minimumGrade.label)+ · max \(watchlist.maximumPrice.usd)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                outcomeChip
            }

            Spacer(minLength: 0)

            if isTappable {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 6)
        .frame(minHeight: 56)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let art {
            AsyncImage(url: art.imageURLSmall) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fill)
                default:
                    Color.black.opacity(0.15)
                }
            }
            .frame(width: 44, height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(passed ? Brand.sealSolid.opacity(0.5) : Brand.guardrail.opacity(0.5), lineWidth: 1)
            }
        } else {
            // Always the card photo, never a status icon standing in for
            // it — pass/fail already has its own dedicated line below
            // (`outcomeChip`); this spot is strictly "no photo yet."
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Brand.surface)
                .frame(width: 44, height: 60)
                .overlay {
                    Image(systemName: "photo")
                        .font(.system(size: 16))
                        .foregroundStyle(.tertiary)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(passed ? Brand.sealSolid.opacity(0.5) : Brand.guardrail.opacity(0.5), lineWidth: 1)
                }
        }
    }

    private var passed: Bool { report?.passed ?? (watchlist.status != .blocked) }

    @ViewBuilder
    private var outcomeChip: some View {
        Group {
            switch watchlist.status {
            case .monitoring:
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Label(
                        "Monitoring — checked \(watchlist.lastCheckedAt.elapsedLabel(since: context.date))",
                        systemImage: "dot.radiowaves.left.and.right"
                    )
                    .foregroundStyle(.secondary)
                }
            case .listingFound, .verifying:
                Label(watchlist.status.label, systemImage: "dot.radiowaves.left.and.right")
                    .foregroundStyle(Brand.seal)
            case .awaitingReview:
                Label("Passed — awaiting your approval", systemImage: "seal.fill")
                    .foregroundStyle(Brand.seal)
            case .completed:
                Label("Transaction completed", systemImage: "seal.fill")
                    .foregroundStyle(Brand.seal)
            case .blocked:
                Label("Blocked — no payment made", systemImage: "hand.raised.fill")
                    .foregroundStyle(Brand.guardrail)
            }
        }
        .font(.caption2.weight(.medium))
        .labelStyle(.titleAndIcon)
    }
}
