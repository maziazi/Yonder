//
//  PokemonTCGService.swift
//  Yonder — Provenance
//
//  Source of real card photos & prices: our own backend's pokemontcg.io
//  mirror (backend/src/cardStore.ts), not api.pokemontcg.io directly. The
//  backend syncs the catalog server-side on a timer and does the
//  search/filter/sort — the device never holds a pokemontcg.io API key and
//  never calls pokemontcg.io itself. See BackendClient.lookupCard/queryCards.
//

import Foundation

actor PokemonTCGService {

    static let shared = PokemonTCGService()

    private var cache: [String: PokemonCardArt?] = [:]
    private var marketplaceCache: [MarketplaceListing]?

    struct MarketplacePage {
        let items: [MarketplaceListing]
        let hasMore: Bool
        /// `nil` means either the backend is unreachable, or the catalog
        /// mirror hasn't finished its first sync yet (~20-37 min cold —
        /// see pokemonSync.ts). Distinguishing those two from "genuinely
        /// no results" is what lets the UI stop blaming the user's Wi-Fi
        /// for a sync that's still in progress.
        let syncedAt: String?
    }

    // MARK: - Used by ProvenanceAgent (single card, for verification)

    /// Finds the single best-matching card by name (+ optional set hint).
    /// Returns `nil` silently if the backend is unreachable or has no
    /// match — the caller is already designed to keep going without real
    /// art, so failure here is not a fatal failure.
    func search(cardName: String, setHint: String? = nil) async -> PokemonCardArt? {
        let cacheKey = "\(cardName.lowercased())|\(setHint?.lowercased() ?? "")"
        if let cached = cache[cacheKey] { return cached }

        guard let card = try? await BackendClient.shared.lookupCard(name: cardName, setHint: setHint),
              let art = Self.art(from: card)
        else {
            cache[cacheKey] = .some(nil)
            return nil
        }
        cache[cacheKey] = .some(art)
        return art
    }

    // MARK: - Used by MarketplaceView (default browse feed)

    /// Default feed for the Marketplace tab before the user types anything.
    /// Curated names (not free-text search) so the first impression is
    /// always relevant — a lesson from `buildListing`: open-ended search
    /// too easily lands on the wrong print/set.
    func browseMarketplace() async -> [MarketplaceListing] {
        if let marketplaceCache { return marketplaceCache }

        let seeds = [
            "Charizard", "Blastoise", "Venusaur", "Pikachu", "Alakazam",
            "Gyarados", "Mewtwo", "Machamp", "Gengar", "Dragonite",
            "Snorlax", "Vaporeon", "Jolteon", "Flareon", "Zapdos",
            "Articuno", "Moltres", "Ninetales", "Arcanine", "Eevee"
        ]

        let listings = await fetchListings(forNames: seeds, setHint: "Base")

        // Seed order is preserved so the demo looks consistent on every
        // run, instead of a random order from concurrency.
        let ordered = seeds.compactMap { name in
            listings.first { $0.cardName.caseInsensitiveCompare(name) == .orderedSame }
        }

        // Don't cache an empty result — if this fails entirely (e.g. the
        // backend is down), the "Try Again" button must actually re-call
        // it, not silently return an empty cache forever.
        if !ordered.isEmpty {
            marketplaceCache = ordered
        }
        return ordered
    }

    /// One page of the full mirrored catalog, sorted server-side ("newest"
    /// or "oldest" by release date). Used for infinite scroll in the
    /// Marketplace tab — unlike `browseMarketplace()`, this isn't limited to
    /// a curated name list, so scrolling to the end surfaces every card.
    func browsePage(page: Int, sort: String, pageSize: Int = 30) async -> MarketplacePage {
        guard let response = try? await BackendClient.shared.queryCards(sort: sort, page: page, pageSize: pageSize)
        else { return MarketplacePage(items: [], hasMore: false, syncedAt: nil) }

        let items = response.items.compactMap(Self.listing)
        let loadedSoFar = (response.page - 1) * response.pageSize + response.items.count
        return MarketplacePage(items: items, hasMore: loadedSoFar < response.total, syncedAt: response.syncedAt)
    }

    /// Live search across the whole mirrored card database — this is what
    /// lets the user find anything, not just what's in the curated feed.
    func searchMarketplace(query: String) async -> [MarketplaceListing] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        guard let response = try? await BackendClient.shared.queryCards(query: trimmed, pageSize: 40)
        else { return [] }
        return response.items.compactMap(Self.listing)
    }

    private func fetchListings(forNames names: [String], setHint: String?) async -> [MarketplaceListing] {
        await withTaskGroup(of: MarketplaceListing?.self) { group in
            for name in names {
                group.addTask {
                    guard let card = try? await BackendClient.shared.lookupCard(name: name, setHint: setHint)
                    else { return nil }
                    return Self.listing(from: card)
                }
            }
            var collected: [MarketplaceListing] = []
            for await item in group {
                if let item { collected.append(item) }
            }
            return collected
        }
    }

    // MARK: - Mapping from the backend's mirrored card shape

    private static func art(from card: MirroredCardResponse) -> PokemonCardArt? {
        guard let small = URL(string: card.imageURLSmall), let large = URL(string: card.imageURLLarge)
        else { return nil }

        return PokemonCardArt(
            id: card.id,
            name: card.name,
            setName: card.setName,
            cardNumber: card.cardNumber,
            rarity: card.rarity,
            imageURLSmall: small,
            imageURLLarge: large
        )
    }

    private static func listing(from card: MirroredCardResponse) -> MarketplaceListing? {
        guard let small = URL(string: card.imageURLSmall), let large = URL(string: card.imageURLLarge)
        else { return nil }

        return MarketplaceListing(
            id: card.id,
            cardName: card.name,
            setName: card.setName,
            cardNumber: card.cardNumber,
            rarity: card.rarity,
            category: card.category,
            imageURLSmall: small,
            imageURLLarge: large,
            price: card.price,
            merchant: card.merchant
        )
    }
}
