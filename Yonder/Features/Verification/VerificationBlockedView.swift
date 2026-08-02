//
//  VerificationBlockedView.swift
//  Yonder — Provenance
//
//  Frame 5b. Deliberately the CALMEST screen in the entire app.
//  No celebration animation, no alarm red, no error haptic.
//  A guardrail doing its job is good news — the visual tone has to say so.
//

import SwiftUI

struct VerificationBlockedView: View {
    let report: VerificationReport
    @Environment(AppModel.self) private var model

    private var listing: Listing { report.listing }

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    Image(systemName: "hand.raised.fill")
                        .font(.system(size: 46, weight: .medium))
                        .foregroundStyle(Brand.guardrail)
                        .padding(.top, 8)

                    Text("Transaction Blocked")
                        .font(.title2.weight(.bold))

                    Text("The agent stopped before any payment was made.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 4)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(Brand.guardrail)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("No payment made")
                            .font(.subheadline.weight(.semibold))
                        Text("$0 spent. A Prava session was never created, and no virtual card was issued.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
                .frame(minHeight: 44)
            }
            .listRowBackground(Brand.surface)

            Section("Stopped at step") {
                VStack(alignment: .leading, spacing: 6) {
                    Text(report.failedStep?.title ?? "Verification")
                        .font(.subheadline.weight(.semibold))
                    Text(report.failedStep?.evidence ?? "The check did not pass.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            }
            .listRowBackground(Brand.surface)

            Section {
                ForEach(report.steps) { step in
                    StepRow(
                        index: step.id,
                        title: step.title,
                        symbol: step.symbol,
                        state: step.state,
                        evidence: step.evidence
                    )
                }
            } header: {
                Text("Inspection trail")
            } footer: {
                Text("Steps after the failure point are deliberately not run — once one piece of evidence doesn't match, there's no point continuing.")
            }
            .listRowBackground(Brand.surface)

            Section {
                // The card photo is still shown — the photo itself could be
                // real; what's fake is the certificate number. Showing the
                // photo here reinforces that the guardrail judges the data,
                // not just rejecting a listing that "looks suspicious."
                SlabArtwork(
                    certificateNumber: listing.certificateNumber,
                    grade: listing.grade,
                    cardName: listing.cardName,
                    imageURL: listing.art?.imageURLLarge
                )
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } header: {
                Text("Rejected listing")
            } footer: {
                Text("\(listing.price.usd) asked by \(listing.sellerHandle) — the card photo may be real, but its certificate number isn't on record.")
            }
        }
        .listStyle(.insetGrouped)
        .energeticSurface(accent: Brand.guardrail)
        .navigationTitle("Verification Result")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .safeAreaInset(edge: .bottom) {
            PrimaryActionBar(
                title: "Back to Watchlist",
                caption: "The agent keeps monitoring for other matching listings.",
                isProminent: false
            ) {
                model.returnToWatchlist()
            }
        }
    }
}
