//
//  ProcessingCheckoutView.swift
//  Yonder — Provenance
//
//  Frame 8. Deliberately reuses Frame 4's motion pattern: the user has
//  already learned to read this step-list once, no need to teach it again.
//

import SwiftUI

struct ProcessingCheckoutView: View {
    let report: VerificationReport
    @Environment(AppModel.self) private var model

    private var completedCount: Int {
        model.checkoutSteps.filter { $0.state == .passed }.count
    }

    var body: some View {
        @Bindable var model = model

        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(report.listing.price.usd)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                    Text("\(report.listing.cardName) · \(report.listing.merchant)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            }
            .listRowBackground(Brand.surface)

            Section {
                ForEach(model.checkoutSteps) { step in
                    StepRow(
                        index: step.id,
                        title: step.title,
                        symbol: step.symbol,
                        state: step.state
                    )
                }
            } header: {
                Text("Checkout steps")
            } footer: {
                Text("Don't close the app. The virtual card is already bound to this merchant and amount.")
            }
            .listRowBackground(Brand.surface)

            // Waiting on payment is the most anxious moment in the whole
            // flow. The space below the step list is filled with a
            // reaffirmation of the limits, not left empty.
            Section("Limits in effect") {
                MandateGuaranteeRow(
                    symbol: "lock.shield",
                    title: "Cap locked",
                    detail: "The card can't be charged above \(report.listing.price.usd)."
                )
                MandateGuaranteeRow(
                    symbol: "building.2",
                    title: "Merchant locked",
                    detail: report.listing.merchant
                )
                MandateGuaranteeRow(
                    symbol: "trash",
                    title: "Single use",
                    detail: "The card is destroyed the moment checkout completes."
                )
            }
            .listRowBackground(Brand.surface)
        }
        .listStyle(.insetGrouped)
        .energeticSurface()
        .navigationTitle("Processing")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .interactiveDismissDisabled()
        .safeAreaInset(edge: .top, spacing: 0) {
            PipelineProgressBar(completed: completedCount, total: model.checkoutSteps.count)
                .padding(.horizontal, Brand.gutter)
                .padding(.bottom, 8)
        }
        .task {
            await model.runCheckout(for: report)
        }
        .alert(
            "Checkout Failed",
            isPresented: Binding(
                get: { model.checkoutFailureMessage != nil },
                set: { if !$0 { model.checkoutFailureMessage = nil } }
            ),
            presenting: model.checkoutFailureMessage
        ) { _ in
            Button("Back to Watchlist") { model.returnToWatchlist() }
        } message: { message in
            Text(message)
        }
    }
}
