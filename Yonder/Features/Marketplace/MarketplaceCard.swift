//
//  MarketplaceCard.swift
//  Yonder — Provenance
//
//  Grid cell in the Marketplace tab. A different job from SlabArtwork:
//  here the card appears as merchandise (photo + price + store), not as
//  evidence under inspection — hence no PSA/grading-label chrome.
//

import SwiftUI

struct MarketplaceCard: View {
    let listing: MarketplaceListing
    /// Non-nil if this card happens to already be on the user's watchlist —
    /// shown as a badge over the photo, so the user instantly recognizes
    /// "oh, this is the one I'm after" without opening the detail view.
    var watchStatus: WatchStatus?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            thumbnail

            VStack(alignment: .leading, spacing: 2) {
                Text(listing.cardName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)

                Text(listing.setName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack {
                    Text(listing.price.usd)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Brand.seal)
                    Spacer(minLength: 4)
                    RarityChip(rarity: listing.rarity)
                }
                .padding(.top, 2)

                Text(listing.merchant)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .padding(10)
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: Brand.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Brand.cardRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private var thumbnail: some View {
        ZStack(alignment: .topLeading) {
            AsyncImage(url: listing.imageURLSmall, transaction: Transaction(animation: .smooth(duration: 0.3))) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fill)
                case .failure:
                    ZStack {
                        Brand.backgroundBase
                        Image(systemName: "photo.badge.exclamationmark")
                            .foregroundStyle(.tertiary)
                    }
                default:
                    ZStack {
                        Brand.backgroundBase
                        ProgressView().tint(Brand.seal)
                    }
                }
            }
            .aspectRatio(2.5 / 3.5, contentMode: .fill)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            if let watchStatus {
                WatchStatusBadge(status: watchStatus)
                    .padding(6)
            }
        }
    }
}

/// Small "Watching — <status>" pill in the corner of the photo. Color
/// follows the same status meaning used on the Dashboard: gold for
/// positive progress, guardrail blue for blocked.
struct WatchStatusBadge: View {
    let status: WatchStatus

    var body: some View {
        Label(label, systemImage: symbol)
            .font(.caption2.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.black.opacity(0.55), in: Capsule())
            .foregroundStyle(color)
    }

    private var label: String {
        switch status {
        case .monitoring: "Watching"
        case .listingFound, .verifying: "Checking"
        case .awaitingReview: "Passed"
        case .completed: "Owned"
        case .blocked: "Blocked"
        }
    }

    private var symbol: String {
        switch status {
        case .monitoring: "eye.fill"
        case .listingFound, .verifying: "checkmark.shield"
        case .awaitingReview: "checkmark.seal.fill"
        case .completed: "checkmark.circle.fill"
        case .blocked: "hand.raised.fill"
        }
    }

    private var color: Color {
        status == .blocked ? Brand.guardrail : Brand.seal
    }
}

struct RarityChip: View {
    let rarity: String

    var body: some View {
        Text(rarity)
            .font(.caption2.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Brand.sealSolid.opacity(0.16), in: Capsule())
            .foregroundStyle(Brand.seal)
    }
}

// MARK: - Skeleton loading

struct MarketplaceCardSkeleton: View {
    @State private var isPulsing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(0.06))
                .aspectRatio(2.5 / 3.5, contentMode: .fill)

            RoundedRectangle(cornerRadius: 4).fill(.white.opacity(0.08)).frame(height: 12).frame(maxWidth: 100)
            RoundedRectangle(cornerRadius: 4).fill(.white.opacity(0.05)).frame(height: 9).frame(maxWidth: 70)
            RoundedRectangle(cornerRadius: 4).fill(.white.opacity(0.08)).frame(height: 12).frame(maxWidth: 60)
        }
        .padding(10)
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: Brand.cardRadius, style: .continuous))
        .opacity(isPulsing ? 0.55 : 1)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                isPulsing = true
            }
        }
        .accessibilityHidden(true)
    }
}
