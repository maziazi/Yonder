//
//  VerificationProgressView.swift
//  Yonder — Provenance
//
//  Frame 4. The main energetic beat — this is where the product's
//  differentiator (cert-lookup) is seen working, not just claimed.
//

import SwiftUI

struct VerificationProgressView: View {
    let listing: Listing
    @Environment(AppModel.self) private var model

    private var completedCount: Int {
        model.verificationSteps.filter { $0.state == .passed || $0.state == .failed }.count
    }

    private var isRunning: Bool {
        model.verificationSteps.contains { $0.state == .running || $0.state == .pending }
    }

    var body: some View {
        List {
            Section {
                listingHeader
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section {
                ForEach(model.verificationSteps) { step in
                    StepRow(
                        index: step.id,
                        title: step.title,
                        symbol: step.symbol,
                        state: step.state,
                        evidence: step.evidence
                    )
                }
            } header: {
                Text("Verification pipeline")
            } footer: {
                Text("If a step fails, the next steps don't run and the transaction stops before any money moves.")
            }
            .listRowBackground(Brand.surface)
        }
        .listStyle(.insetGrouped)
        .energeticSurface()
        .navigationTitle("Verifying")
        .navigationBarTitleDisplayMode(.inline)
        // A critical async process — the user shouldn't be able to back out mid-way.
        .navigationBarBackButtonHidden(isRunning)
        .interactiveDismissDisabled(isRunning)
        .safeAreaInset(edge: .top, spacing: 0) {
            PipelineProgressBar(completed: completedCount, total: model.verificationSteps.count)
                .padding(.horizontal, Brand.gutter)
                .padding(.bottom, 8)
        }
    }

    private var listingHeader: some View {
        VStack(spacing: 12) {
            SlabArtwork(
                certificateNumber: listing.certificateNumber,
                grade: listing.grade,
                cardName: listing.cardName,
                imageURL: listing.art?.imageURLLarge
            )

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(listing.price.usd)
                        .font(.title3.weight(.bold))
                    Spacer(minLength: 12)
                    Label("$0 moved", systemImage: "lock.fill")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .layoutPriority(1)
                }
                Text("\(listing.merchant) · \(listing.sellerHandle)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
    }
}
