//
//  VerificationPassView.swift
//  Yonder — Provenance
//
//  Frame 5a. The second energetic beat. The hero is a gold seal being
//  stamped — not a generic green checkmark — because "certified" is this
//  product's promise, and that's what people should remember from a screenshot.
//

import SwiftUI

struct VerificationPassView: View {
    let report: VerificationReport
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private var listing: Listing { report.listing }

    var body: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    SealStamp(size: 112)

                    Text("Verification Passed")
                        .font(.title2.weight(.bold))

                    Text("4 of 4 steps checked and matched against official records.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 8)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section {
                SlabArtwork(
                    certificateNumber: listing.certificateNumber,
                    grade: listing.grade,
                    cardName: listing.cardName,
                    imageURL: listing.art?.imageURLLarge,
                    highlightsLabel: true
                )
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } footer: {
                Text("The gold box marks the part of the label where the certificate number was read.")
            }

            Section("Inspection evidence") {
                ForEach(report.steps) { step in
                    EvidenceRow(
                        title: step.title,
                        value: step.evidence ?? "—",
                        symbol: step.symbol
                    )
                }
            }
            .listRowBackground(Brand.surface)

            Section("Listing") {
                LabeledContent("Price", value: listing.price.usd)
                LabeledContent("Merchant", value: listing.merchant)
                LabeledContent("Seller", value: listing.sellerHandle)
            }
            .listRowBackground(Brand.surface)
        }
        .listStyle(.insetGrouped)
        .energeticSurface()
        .navigationTitle("Verification Result")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryActionBar(
                title: "Continue to Payment",
                systemImage: "arrow.right",
                caption: "No money moves until you approve in the next step."
            ) {
                model.openMandate(for: report)
            }
        }
    }
}

// MARK: - Evidence row

struct EvidenceRow: View {
    let title: String
    let value: String
    let symbol: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Brand.verified)
                .font(.system(size: 18))
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                Text(value)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            Image(systemName: symbol)
                .font(.system(size: 14))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Bottom action bar

/// The CTA sits in the bottom safe area (thumb reach), with one line of
/// context above it — so the user knows the consequence before tapping.
struct PrimaryActionBar: View {
    let title: String
    var systemImage: String?
    var caption: String?
    var role: ButtonRole?
    var isProminent: Bool = true
    let action: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            if let caption {
                Text(caption)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Brand.gutter)
            }

            Group {
                if isProminent {
                    button.buttonStyle(.borderedProminent).tint(Brand.seal)
                } else {
                    // Non-prominent actions use .bordered, not a gray-tinted
                    // prominent style — a gray fill reads as a disabled button.
                    button.buttonStyle(.bordered).tint(Brand.guardrail)
                }
            }
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .padding(.horizontal, Brand.gutter)
        }
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(.bar)
    }

    private var button: some View {
        Button(role: role) {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 6) {
                Text(title).fontWeight(.semibold)
                if let systemImage {
                    Image(systemName: systemImage).font(.footnote.weight(.bold))
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}
