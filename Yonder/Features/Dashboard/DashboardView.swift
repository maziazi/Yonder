//
//  DashboardView.swift
//  Yonder — Provenance
//
//  Frame 2. Hub of the flow. Its main job isn't to display data — it's to
//  prove the agent is working while the user isn't watching.
//

import SwiftUI

struct DashboardView: View {
    @Environment(AppModel.self) private var model
    @State private var isMonitoringExpanded = false

    var body: some View {
        @Bindable var model = model

        NavigationStack(path: $model.path) {
            Group {
                if model.watchlists.isEmpty {
                    emptyState
                } else {
                    watchlistList
                }
            }
            .navigationTitle("My Watchlist")
            .toolbar { toolbarContent }
            .overlay(alignment: .top) {
                if let banner = model.banner {
                    ListingBanner(
                        listing: banner.listing,
                        onOpen: { model.openVerification(for: banner.listing) },
                        onDismiss: { withAnimation(.smooth) { model.banner = nil } }
                    )
                    .zIndex(1)
                }
            }
            .navigationDestination(for: Route.self) { route in
                destination(for: route)
                    // The transaction flow has its own CTA below — two layers
                    // of bottom chrome would fight for thumb space.
                    .toolbar(.hidden, for: .tabBar)
            }
            .sheet(item: $model.verifyingListing) { listing in
                NavigationStack {
                    VerificationModalContent(listing: listing)
                }
            }
        }
    }

    // MARK: - List

    private var watchlistList: some View {
        List {
            if !active.isEmpty {
                Section {
                    Button {
                        Haptics.selection()
                        withAnimation(.snappy) { isMonitoringExpanded.toggle() }
                    } label: {
                        HStack(spacing: 12) {
                            PulsingDot(isActive: true)
                            Text("\(active.count) actively monitoring")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .rotationEffect(.degrees(isMonitoringExpanded ? 90 : 0))
                        }
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityValue(isMonitoringExpanded ? "Expanded" : "Collapsed")

                    if isMonitoringExpanded {
                        ForEach(active) { watchlist in
                            row(for: watchlist)
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        withAnimation { model.deleteWatchlist(watchlist) }
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                } header: {
                    Text("Currently monitoring")
                }
                .listRowBackground(Brand.surface)
            }

            if !history.isEmpty {
                Section {
                    ForEach(history) { watchlist in
                        historyRow(for: watchlist)
                    }
                } header: {
                    Text("Card status")
                } footer: {
                    Text("Every card you're tracking, from first scan to final result.")
                }
                .listRowBackground(Brand.surface)
            }
        }
        .listStyle(.insetGrouped)
        .energeticSurface()
    }

    private func row(for watchlist: Watchlist) -> some View {
        WatchlistRow(watchlist: watchlist, art: model.artByWatchlist[watchlist.id])
    }

    /// History rows always have a report by construction (see `history`) — the
    /// verification outcome (pass/blocked, grade, art) is shown directly
    /// rather than hidden behind a tap, since that's the whole point of a
    /// history log. Still-monitoring cards (no report yet) show up here too
    /// now — same live status as "Currently monitoring", just permanently
    /// visible instead of collapsed — but aren't tappable, since there's no
    /// verification result to open yet.
    @ViewBuilder
    private func historyRow(for watchlist: Watchlist) -> some View {
        let hasReport = model.reportsByWatchlist[watchlist.id] != nil
        let row = VerificationHistoryRow(
            watchlist: watchlist,
            report: model.reportsByWatchlist[watchlist.id],
            art: model.artByWatchlist[watchlist.id],
            isTappable: hasReport
        )
        if hasReport {
            Button {
                model.openResult(for: watchlist)
            } label: {
                row
            }
            .buttonStyle(.plain)
        } else {
            row
        }
    }

    /// No report yet — still queued, listing search in progress, or the
    /// verification pipeline is actively running. Nothing to preview, so
    /// this stays collapsed behind the count above by default.
    private var active: [Watchlist] {
        model.watchlists.filter { model.reportsByWatchlist[$0.id] == nil }
    }

    /// Every watchlist item, newly-added or long-finished — "Card status" is
    /// the permanent, always-visible counterpart to the collapsed "Currently
    /// monitoring" summary above: the same in-progress cards show here too
    /// (live status, not tappable), not just ones with a finished report.
    private var history: [Watchlist] {
        model.watchlists
    }

    // MARK: - Empty state

    private var emptyState: some View {
        ContentUnavailableView {
            Label {
                Text("Nothing here yet")
            } icon: {
                SealMark(size: 56, isAuthenticated: false)
            }
        } description: {
            Text("Find a card in Browse, then add it to start watching.")
        } actions: {
            Button("Go to Browse") {
                Haptics.selection()
                model.selectedTab = .marketplace
            }
            .buttonStyle(.borderedProminent)
            .tint(Brand.seal)
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                Haptics.selection()
                model.isPresentingAddWatchlist = true
            } label: {
                Label("Add", systemImage: "plus")
            }
        }
    }

    // MARK: - Routes

    @ViewBuilder
    private func destination(for route: Route) -> some View {
        switch route {
        case .mandate(let report):
            MandateSummaryView(report: report)

        case .processing(let report):
            ProcessingCheckoutView(report: report)

        case .receipt(let receipt):
            ReceiptView(receipt: receipt)
        }
    }
}

/// A gentle pulse, not neon. This is the "energetic" element the user sees
/// most often, so it has to be the calmest one.
struct PulsingDot: View {
    var isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isExpanded = false

    var body: some View {
        ZStack {
            Circle()
                .fill(Brand.sealSolid)
                .frame(width: 10, height: 10)

            Circle()
                .stroke(Brand.sealSolid, lineWidth: 1.5)
                .frame(width: 10, height: 10)
                .scaleEffect(isExpanded ? 2.6 : 1)
                .opacity(isExpanded ? 0 : 0.8)
        }
        .frame(width: 28, height: 28)
        .opacity(isActive ? 1 : 0.3)
        .onAppear {
            guard isActive, !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) {
                isExpanded = true
            }
        }
        .accessibilityHidden(true)
    }
}
