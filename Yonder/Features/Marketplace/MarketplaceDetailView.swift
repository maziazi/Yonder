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
                title: watchStatus == nil ? "Start" : "Already Monitoring",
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
        CardWindow(imageURL: listing.imageURLLarge)
    }
}

// MARK: - Card photo

/// Front-only — no flip. A real official card-back image would be
/// copyrighted Nintendo/Pokémon Company artwork we don't have rights to
/// (confirmed no free source provides it either), so rather than fake it
/// with a brand placeholder, this just shows the one real photo we have.
private struct CardWindow: View {
    let imageURL: URL?

    var body: some View {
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
        .frame(maxWidth: 220)
        .aspectRatio(2.5 / 3.5, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: Brand.slabRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Brand.slabRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        }
    }
}
