//
//  MarketplaceDetailView.swift
//  Yonder — Provenance
//
//  Detail view for one marketplace listing. Reuses SlabArtwork so the
//  "card behind plastic" visual language stays consistent with the
//  verification flow — the difference is there's no PSA grading strip
//  here, since this card hasn't been checked yet; that only happens once
//  the user adds it to a watchlist.
//

import SwiftUI

struct MarketplaceDetailView: View {
    let listing: MarketplaceListing
    @Environment(AppModel.self) private var model

    private var watchStatus: WatchStatus? {
        model.watchlistStatus(forCardNamed: listing.cardName)
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    cardWindow

                    VStack(spacing: 4) {
                        Text(listing.cardName)
                            .font(.title3.weight(.bold))
                        Text("\(listing.setName) · #\(listing.cardNumber)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let watchStatus {
                        WatchStatusBadge(status: watchStatus)
                    }
                }
                .frame(maxWidth: .infinity)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section("Listing detail") {
                LabeledContent("Price", value: listing.price.usd)
                LabeledContent("Store", value: listing.merchant)
                LabeledContent("Rarity", value: listing.rarity)
                LabeledContent("Category", value: listing.category)
            }
            .listRowBackground(Brand.surface)
        }
        .listStyle(.insetGrouped)
        .energeticSurface()
        .navigationTitle("Card Detail")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            PrimaryActionBar(
                title: watchStatus == nil ? "Add to Watchlist" : "Already Monitoring",
                systemImage: watchStatus == nil ? "plus.circle" : "checkmark",
                caption: watchStatus == nil
                    ? "The agent will watch the merchant and verify authenticity before you pay."
                    : "See its progress in the Watch tab.",
                isProminent: watchStatus == nil
            ) {
                if watchStatus == nil {
                    model.beginWatching(listing)
                }
            }
        }
    }

    private var cardWindow: some View {
        FlippableCardWindow(imageURL: listing.imageURLLarge, cardName: listing.cardName, rarity: listing.rarity)
    }
}

// MARK: - Flip

/// Tap or drag to flip. The Pokémon TCG API only ever gives us a front
/// photo — there's no real "back" image to show, and recreating the actual
/// Pokémon card-back artwork would just be copying someone else's IP. The
/// back is our own design instead: the app's seal motif, so flipping a
/// card reveals a small piece of brand rather than a fake photo.
private struct FlippableCardWindow: View {
    let imageURL: URL?
    let cardName: String
    let rarity: String

    @State private var isFlipped = false
    @State private var dragRotation: Double = 0

    var body: some View {
        ZStack {
            front.opacity(isFlipped ? 0 : 1)
            back
                .opacity(isFlipped ? 1 : 0)
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
        }
        .frame(maxWidth: 220)
        .aspectRatio(2.5 / 3.5, contentMode: .fit)
        .rotation3DEffect(
            .degrees((isFlipped ? 180 : 0) + dragRotation),
            axis: (x: 0, y: 1, z: 0),
            perspective: 0.4
        )
        .gesture(
            DragGesture(minimumDistance: 8)
                .onChanged { value in
                    dragRotation = Double(value.translation.width / 2.4).clamped(to: -70...70)
                }
                .onEnded { value in
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) {
                        dragRotation = 0
                        if abs(value.translation.width) > 60 {
                            isFlipped.toggle()
                        }
                    }
                }
        )
        .onTapGesture {
            Haptics.selection()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) {
                isFlipped.toggle()
            }
        }
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(isFlipped ? "Card back" : cardName)
        .accessibilityHint(isFlipped ? "Double tap to show the photo" : "Double tap to flip the card")
    }

    private var front: some View {
        AsyncImage(url: imageURL, transaction: Transaction(animation: .smooth(duration: 0.4))) { phase in
            switch phase {
            case .success(let image):
                image.resizable().aspectRatio(2.5 / 3.5, contentMode: .fit)
            case .failure:
                ZStack {
                    Brand.surface
                    Image(systemName: "photo.badge.exclamationmark")
                        .font(.largeTitle)
                        .foregroundStyle(.tertiary)
                }
            default:
                ZStack {
                    Brand.surface
                    ProgressView().tint(Brand.seal)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: Brand.slabRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Brand.slabRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        }
    }

    private var back: some View {
        ZStack {
            Color(red: 0.10, green: 0.095, blue: 0.09)

            RoundedRectangle(cornerRadius: Brand.slabRadius - 6, style: .continuous)
                .strokeBorder(Brand.sealSolid.opacity(0.5), lineWidth: 2)
                .padding(10)

            VStack(spacing: 10) {
                SealMark(size: 64)
                VStack(spacing: 2) {
                    Text(cardName)
                        .font(.caption.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    Text(rarity)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: Brand.slabRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Brand.slabRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        }
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
