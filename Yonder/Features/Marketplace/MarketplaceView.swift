//
//  MarketplaceView.swift
//  Yonder — Provenance
//
//  "Browse" tab, leftmost. Not part of the linear Frame 1-10 transaction
//  flow — its purpose is the opposite: answer "what cards exist in the
//  catalog," a source of ideas before a user creates a watchlist. Photo &
//  price are real data from the Pokémon TCG API; store names are curated
//  on our side. Renamed from "Marketplace" — this screen never sells
//  anything directly, it's a browse/search surface that feeds Frame 1.
//
//  The default feed pages through the ENTIRE synced catalog (see
//  `PokemonTCGService.browsePage`), not a short curated list — scrolling to
//  the bottom keeps loading more until every matching card has been shown.
//  The search bar bypasses paging entirely and queries the live database
//  directly, so anything the user types can be found in one shot.
//
//  Layout: a catalog-status card sits above the search field and scrolls
//  away with the grid. The search field itself lives in the nav bar's
//  drawer (`.searchable(placement: .navigationBarDrawer)`), which iOS pins
//  in place under the title independent of the ScrollView beneath it —
//  so it stays put once the status card scrolls out of view.
//

import SwiftUI

struct MarketplaceView: View {
    @Environment(AppModel.self) private var model

    @State private var listings: [MarketplaceListing] = []
    @State private var loadState: LoadState = .loading
    @State private var currentPage = 1
    @State private var hasMorePages = true
    @State private var isLoadingMore = false

    @State private var searchText = ""
    @State private var searchResults: [MarketplaceListing] = []
    @State private var searchState: LoadState = .loaded

    /// Filter/sort only apply to the curated (paginated) feed — search
    /// results are already a narrow, user-chosen set.
    @State private var sortOrder: SortOrder = .latest
    @State private var selectedRarity: String?

    private enum LoadState { case loading, loaded, failed }

    private enum SortOrder: String, CaseIterable, Identifiable {
        case latest = "Latest Update"
        case oldest = "Oldest Added"
        var id: String { rawValue }

        var backendValue: String {
            switch self {
            case .latest: "newest"
            case .oldest: "oldest"
            }
        }
    }

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Whichever list is actually on screen right now — search results
    /// while the user is typing, the paginated feed otherwise.
    private var activeListings: [MarketplaceListing] {
        isSearching ? searchResults : listings
    }

    private var activeLoadState: LoadState {
        isSearching ? searchState : loadState
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                CatalogStatusCard(health: model.backendHealth)

                stateContent
            }
            .background(EnergeticBackground())
            .navigationTitle("Browse")
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search any card"
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    filterMenu
                }
            }
            .navigationDestination(for: MarketplaceListing.self) { listing in
                MarketplaceDetailView(listing: listing)
            }
            .refreshable {
                if isSearching {
                    await runSearch(force: true)
                } else {
                    await load(forceRefresh: true)
                }
                await model.checkBackendHealth()
            }
        }
        .task { await load() }
        .task { await model.checkBackendHealth() }
        .task(id: searchText) { await runSearch() }
        .onChange(of: sortOrder) { _, _ in
            Task { await load(forceRefresh: true) }
        }
        .onChange(of: selectedRarity) { _, _ in
            Task { await topUpIfFilterIsStarved() }
        }
    }

    @ViewBuilder
    private var stateContent: some View {
        switch activeLoadState {
        case .loading:
            skeletonGrid
        case .failed:
            failureState
        case .loaded:
            if isSearching {
                if activeListings.isEmpty { noSearchResultsState } else { grid }
            } else if filteredListings.isEmpty {
                emptyState
            } else {
                grid
            }
        }
    }

    // MARK: - Grid

    private var grid: some View {
        VStack(spacing: 0) {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(filteredListings) { listing in
                    NavigationLink(value: listing) {
                        MarketplaceCard(
                            listing: listing,
                            watchStatus: model.watchlistStatus(forCardNamed: listing.cardName)
                        )
                    }
                    .buttonStyle(.plain)
                    .onAppear { loadMoreIfNeeded(currentItem: listing) }
                }
            }
            .padding(.horizontal, Brand.gutter)
            .padding(.top, 12)
            .padding(.bottom, 8)

            if !isSearching, isLoadingMore {
                ProgressView()
                    .padding(.vertical, 16)
            }
        }
    }

    private var rarities: [String] {
        Array(Set(listings.map(\.rarity))).sorted()
    }

    private var filteredListings: [MarketplaceListing] {
        guard !isSearching else { return activeListings }
        guard let selectedRarity else { return activeListings }
        return activeListings.filter { $0.rarity == selectedRarity }
    }

    /// Triggers the next page once the user scrolls near the end of what's
    /// currently loaded — the mechanism that makes "every card, eventually"
    /// true without loading the whole catalog up front.
    private func loadMoreIfNeeded(currentItem: MarketplaceListing) {
        guard !isSearching else { return }
        let thresholdIndex = filteredListings.index(filteredListings.endIndex, offsetBy: -4, limitedBy: filteredListings.startIndex) ?? filteredListings.startIndex
        guard let currentIndex = filteredListings.firstIndex(where: { $0.id == currentItem.id }) else { return }
        if currentIndex >= thresholdIndex {
            Task { await loadMore() }
        }
    }

    // MARK: - Filter menu (beside the search bar)

    private var filterMenu: some View {
        Menu {
            Picker("Sort", selection: $sortOrder) {
                ForEach(SortOrder.allCases) { order in
                    Text(order.rawValue).tag(order)
                }
            }
            Picker("Rarity", selection: $selectedRarity) {
                Text("All Rarities").tag(nil as String?)
                ForEach(rarities, id: \.self) { rarity in
                    Text(rarity).tag(Optional(rarity))
                }
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease.circle")
        }
        .disabled(isSearching)
    }

    // MARK: - Loading / empty / failed

    private var skeletonGrid: some View {
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(0..<6, id: \.self) { _ in
                MarketplaceCardSkeleton()
            }
        }
        .padding(.horizontal, Brand.gutter)
        .padding(.top, 12)
    }

    private var failureState: some View {
        ContentUnavailableView {
            Label(isSearching ? "Search failed" : "Couldn't load the catalog", systemImage: "wifi.slash")
        } description: {
            Text("Check your internet connection, then try again.")
        } actions: {
            Button("Try Again") {
                Task {
                    if isSearching {
                        await runSearch(force: true)
                    } else {
                        await load(forceRefresh: true)
                    }
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(Brand.seal)
        }
        .frame(minHeight: 360)
    }

    private var emptyState: some View {
        ContentUnavailableView(
            selectedRarity == nil ? "No cards yet" : "No \(selectedRarity ?? "") cards found",
            systemImage: "square.grid.2x2",
            description: Text(
                selectedRarity == nil
                    ? "The catalog is empty right now. Try again later."
                    : "Every card in the catalog has been checked — none match this rarity."
            )
        )
        .frame(minHeight: 360)
    }

    private var noSearchResultsState: some View {
        ContentUnavailableView.search(text: searchText)
            .frame(minHeight: 360)
    }

    // MARK: - Load data

    private func load(forceRefresh: Bool = false) async {
        guard listings.isEmpty || forceRefresh else { return }
        loadState = .loading
        listings = []
        currentPage = 1
        hasMorePages = true
        await loadMore()
    }

    private func loadMore() async {
        guard hasMorePages, !isLoadingMore else { return }
        isLoadingMore = true

        let page = await PokemonTCGService.shared.browsePage(page: currentPage, sort: sortOrder.backendValue)
        listings.append(contentsOf: page.items)
        hasMorePages = page.hasMore
        currentPage += 1
        isLoadingMore = false
        loadState = (listings.isEmpty && !hasMorePages) ? .failed : .loaded

        await topUpIfFilterIsStarved()
    }

    /// A restrictive rarity filter can leave the screen looking empty even
    /// though more matching cards exist further down the catalog — keep
    /// pulling pages automatically in that case, capped so a rarity that
    /// matches nothing doesn't silently fetch the entire catalog.
    private func topUpIfFilterIsStarved() async {
        guard !isSearching, selectedRarity != nil, hasMorePages, !isLoadingMore, currentPage <= 15,
              filteredListings.count < 8
        else { return }
        await loadMore()
    }

    /// Debounced live search — waits for a pause in typing before hitting
    /// the network, so every keystroke doesn't fire its own request.
    private func runSearch(force: Bool = false) async {
        guard isSearching else {
            searchState = .loaded
            return
        }

        if !force {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
        }

        searchState = .loading
        let result = await PokemonTCGService.shared.searchMarketplace(query: searchText)
        guard !Task.isCancelled else { return }
        searchResults = result
        searchState = .loaded
    }
}

// MARK: - Catalog status card

/// Sits above the search field, scrolls away with the rest of the content.
/// Answers the same first question `AgentStatusCard` answers on the
/// Dashboard — "is this real?" — by showing the actual synced card count
/// and how fresh it is, reusing `AppModel.backendHealth` rather than a new
/// network call.
private struct CatalogStatusCard: View {
    let health: AppModel.BackendHealth

    var body: some View {
        HStack(spacing: 14) {
            PulsingDot(isActive: isLive)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            SealMark(size: 34, isAuthenticated: isLive)
        }
        .padding(16)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: Brand.cardRadius, style: .continuous))
        .padding(.horizontal, Brand.gutter)
        .padding(.top, 8)
    }

    private var isLive: Bool {
        if case .ready = health { return true }
        return false
    }

    private var title: String {
        switch health {
        case .checking:    "Checking catalog…"
        case .ready:        "Catalog synced"
        case .syncing:      "Catalog syncing…"
        case .unreachable:  "Catalog unavailable"
        }
    }

    private var subtitle: String {
        switch health {
        case .checking:
            return "Connecting to the card database…"
        case .ready(let count, let syncedAt):
            guard let syncedAt else { return "\(count.formatted()) cards" }
            return "\(count.formatted()) cards · synced \(Self.relativeLabel(for: syncedAt))"
        case .syncing(let count):
            return "\(count.formatted()) cards indexed so far — more on the way"
        case .unreachable:
            return "Check your connection, then pull to refresh"
        }
    }

    private static func relativeLabel(for isoString: String) -> String {
        guard let date = ISO8601DateFormatter().date(from: isoString) else { return "recently" }
        return date.elapsedLabel(since: .now)
    }
}

#Preview {
    MarketplaceView()
        .environment(AppModel())
}
