//
//  ContentView.swift
//  Yonder — Provenance
//
//  Root. Three tabs: Marketplace (browse the market) — Watch (watchlist) —
//  History. The transaction flow isn't a tab — it lives as a push stack
//  inside the "Watch" tab.
//

import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model

        TabView(selection: $model.selectedTab) {
            Tab("Browse", systemImage: "square.grid.2x2", value: AppTab.marketplace) {
                MarketplaceView()
            }

            Tab("Watch", systemImage: "binoculars", value: AppTab.watch) {
                DashboardView()
            }

            Tab("History", systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90", value: AppTab.history) {
                AuditLogView()
            }
        }
        .tint(Brand.seal)
        // Mounted at the root, not inside a single tab — "Add to Watchlist"
        // can be triggered from both the Marketplace and Watch tabs.
        .sheet(isPresented: $model.isPresentingAddWatchlist) {
            AddWatchlistSheet(prefill: model.prefillFromMarketplace)
        }
        .onChange(of: model.isPresentingAddWatchlist) { _, isPresented in
            if !isPresented { model.prefillFromMarketplace = nil }
        }
        .task {
            // `model` above is the local `@Bindable var` shadow (line 17) —
            // capturing that mutable var across the `async let` concurrent
            // region is what Swift 6 strict concurrency rejects. Rebinding
            // to a `let` captures just the (MainActor-isolated) class
            // reference instead, which is safe to use concurrently.
            let appModel = model
            async let health: Void = appModel.checkBackendHealth()
            #if DEBUG
            if let frame = AppModel.launchDemoFrame {
                await appModel.primeDemoFrame(frame)
                await health
                return
            }
            #endif
            appModel.startPolling()
            await health
        }
        .onChange(of: scenePhase) { _, phase in
            // The agent only pulses while the app is foregrounded — in
            // production this work moves to the backend + push notifications.
            if phase == .active {
                model.startPolling()
            } else {
                model.stopPolling()
            }
        }
    }
}

#Preview {
    ContentView()
        .environment(AppModel())
}
