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
        }
    }

    // MARK: - List

    private var watchlistList: some View {
        List {
            Section {
                AgentStatusCard(watchlists: model.watchlists)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            if !active.isEmpty {
                Section {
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
                } header: {
                    Text("Currently monitoring")
                } footer: {
                    Text("The agent checks the merchant every few seconds. Verification runs automatically once a matching listing is found — you don't need to open the app.")
                }
                .listRowBackground(Brand.surface)
            }

            if !settled.isEmpty {
                Section("Watchlist history") {
                    ForEach(settled) { watchlist in
                        row(for: watchlist)
                    }
                }
                .listRowBackground(Brand.surface)
            }

            pipelineExplainer
                .listRowBackground(Brand.surface)
        }
        .listStyle(.insetGrouped)
        .energeticSurface()
    }

    /// A row is tappable only when there's a report waiting to be reviewed.
    @ViewBuilder
    private func row(for watchlist: Watchlist) -> some View {
        if model.reportsByWatchlist[watchlist.id] != nil {
            Button {
                model.openResult(for: watchlist)
            } label: {
                HStack {
                    WatchlistRow(watchlist: watchlist, art: model.artByWatchlist[watchlist.id])
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)
        } else {
            WatchlistRow(watchlist: watchlist, art: model.artByWatchlist[watchlist.id])
        }
    }

    /// Explains the product's differentiator right on the first screen,
    /// while also giving weight to what would otherwise be empty space at
    /// the bottom of the list.
    private var pipelineExplainer: some View {
        Section {
            ForEach(VerificationStep.pipeline) { step in
                HStack(spacing: 12) {
                    Image(systemName: step.symbol)
                        .font(.system(size: 15))
                        .foregroundStyle(Brand.seal)
                        .frame(width: 24)
                    Text(step.title)
                        .font(.subheadline)
                    Spacer(minLength: 0)
                    Text("\(step.id)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 2)
                .frame(minHeight: 44)
            }
        } header: {
            Text("What's checked before any money moves")
        } footer: {
            Text("A failure at any step stops the transaction — a payment session is never created.")
        }
    }

    private var active: [Watchlist] {
        model.watchlists.filter {
            $0.status == .monitoring
                || $0.status == .listingFound
                || $0.status == .verifying
                || $0.status == .awaitingReview
        }
    }

    private var settled: [Watchlist] {
        model.watchlists.filter { $0.status == .completed || $0.status == .blocked }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        ContentUnavailableView {
            Label {
                Text("Nothing being monitored yet")
            } icon: {
                SealMark(size: 56, isAuthenticated: false)
            }
        } description: {
            Text("Add the card you're after. The agent will watch merchants and verify authenticity before any money moves.")
        } actions: {
            Button("Add Watchlist") {
                model.isPresentingAddWatchlist = true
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
                Label("Add Watchlist", systemImage: "plus")
            }
        }

        ToolbarItem(placement: .topBarLeading) {
            Menu {
                Section("Backend") {
                    Label(backendHealthSummary, systemImage: backendHealthSymbol)
                    Button("Check Backend", systemImage: "arrow.clockwise") {
                        Task { await model.checkBackendHealth() }
                    }
                }
                Divider()
                Section("Trigger a listing now") {
                    ForEach(model.watchlists.filter { $0.status == .monitoring }) { watchlist in
                        Button(watchlist.cardName) {
                            Task { await model.discoverListing(for: watchlist) }
                        }
                    }
                }
                Divider()
                Button("Reset demo", systemImage: "arrow.counterclockwise") {
                    withAnimation { model.resetDemo() }
                }
            } label: {
                Label("Demo controls", systemImage: backendHealthBadgeIsWarning ? "exclamationmark.triangle.fill" : "slider.horizontal.3")
            }
        }
    }

    /// Surfaced right in the toolbar icon — if the backend isn't ready,
    /// that's visible the instant you open the app, not something you find
    /// out mid-demo when a screen quietly falls back to a placeholder.
    private var backendHealthBadgeIsWarning: Bool {
        switch model.backendHealth {
        case .ready: false
        case .checking, .syncing, .unreachable: true
        }
    }

    private var backendHealthSummary: String {
        switch model.backendHealth {
        case .checking:
            "Checking backend…"
        case .ready(let count, let syncedAt):
            "Ready — \(count.formatted()) cards" + (syncedAt.map { ", synced \(Self.relativeSyncTime($0))" } ?? "")
        case .syncing(let count):
            "Still syncing — only \(count.formatted()) cards so far"
        case .unreachable(let message):
            "Unreachable: \(message)"
        }
    }

    private var backendHealthSymbol: String {
        switch model.backendHealth {
        case .checking: "hourglass"
        case .ready: "checkmark.circle.fill"
        case .syncing: "arrow.triangle.2.circlepath"
        case .unreachable: "wifi.slash"
        }
    }

    private static func relativeSyncTime(_ iso8601: String) -> String {
        guard let date = ISO8601DateFormatter().date(from: iso8601) else { return iso8601 }
        return date.formatted(.relative(presentation: .named))
    }

    // MARK: - Routes

    @ViewBuilder
    private func destination(for route: Route) -> some View {
        switch route {
        case .verifying(let listing):
            VerificationProgressView(listing: listing)

        case .verificationResult(let report):
            if report.passed {
                VerificationPassView(report: report)
            } else {
                VerificationBlockedView(report: report)
            }

        case .mandate(let report):
            MandateSummaryView(report: report)

        case .processing(let report):
            ProcessingCheckoutView(report: report)

        case .receipt(let receipt):
            ReceiptView(receipt: receipt)
        }
    }
}

// MARK: - Agent status card

/// Gives visual weight to the top of the screen so the list doesn't feel
/// empty, while also answering the user's first question: "what's it doing?"
private struct AgentStatusCard: View {
    let watchlists: [Watchlist]

    private var monitoringCount: Int {
        watchlists.filter { $0.status == .monitoring }.count
    }

    private var lastChecked: Date? {
        watchlists.filter { $0.status == .monitoring }.map(\.lastCheckedAt).max()
    }

    var body: some View {
        HStack(spacing: 14) {
            PulsingDot(isActive: monitoringCount > 0)

            VStack(alignment: .leading, spacing: 3) {
                Text(monitoringCount > 0 ? "Agent active" : "Agent standing by")
                    .font(.headline)

                if let lastChecked, monitoringCount > 0 {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text("\(monitoringCount) watchlist · checked \(lastChecked.elapsedLabel(since: context.date))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .contentTransition(.numericText())
                    }
                } else {
                    Text("No active watchlist")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            SealMark(size: 38, isAuthenticated: monitoringCount > 0)
        }
        .padding(16)
        .background(.background.secondary,
                    in: RoundedRectangle(cornerRadius: Brand.cardRadius, style: .continuous))
        .padding(.vertical, 4)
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
