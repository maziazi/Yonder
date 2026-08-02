//
//  MandateSummaryView.swift
//  Yonder — Provenance
//
//  Frame 6. The last checkpoint before control moves outside the app.
//  Deliberately neutral and data-dense — this is a financial screen, not
//  a place for style.
//

import SwiftUI

struct MandateSummaryView: View {
    let report: VerificationReport
    @Environment(AppModel.self) private var model

    private var listing: Listing { report.listing }

    var body: some View {
        @Bindable var model = model

        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("What you're about to approve")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(listing.price.usd)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                    Text("The exact amount — the agent can't charge more than this.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            }
            .listRowBackground(Brand.surface)

            Section("Item") {
                LabeledContent("Card", value: listing.cardName)
                LabeledContent("Grade", value: "PSA \(listing.grade)")
                LabeledContent("Certificate", value: "#\(listing.certificateNumber)")
                LabeledContent("Verified", value: "4/4 steps")
            }
            .listRowBackground(Brand.surface)

            Section {
                LabeledContent("Merchant", value: listing.merchant)
                LabeledContent("Seller", value: listing.sellerHandle)
            } header: {
                Text("Payment destination")
            } footer: {
                Text("The mandate is locked to this merchant. A payment attempt to any other destination will be rejected.")
            }
            .listRowBackground(Brand.surface)

            Section {
                NavigationLink {
                    PaymentMethodsView()
                } label: {
                    SelectionSummaryRow(
                        symbol: "creditcard.fill",
                        title: "Payment Method",
                        detail: model.selectedPaymentMethod.map { "\($0.brand) \($0.maskedNumber)" } ?? "Prava will choose"
                    )
                }
            } footer: {
                Text("This is the real card Prava will charge, pulled from your account's saved cards — not a card entered in this app.")
            }
            .listRowBackground(Brand.surface)

            Section {
                NavigationLink {
                    ShippingAddressesView()
                } label: {
                    SelectionSummaryRow(
                        symbol: "shippingbox.fill",
                        title: "Shipping Address",
                        detail: model.selectedAddress.map { "\($0.label) · \($0.singleLineSummary)" } ?? "No address added"
                    )
                }
            }
            .listRowBackground(Brand.surface)

            Section {
                MandateGuaranteeRow(
                    symbol: "creditcard",
                    title: "One-time virtual card",
                    detail: "Issued specifically for this transaction, then destroyed."
                )
                MandateGuaranteeRow(
                    symbol: "lock.shield",
                    title: "Hard amount cap",
                    detail: "Card limit = \(listing.price.usd), cannot be redrawn."
                )
                MandateGuaranteeRow(
                    symbol: "faceid",
                    title: "Biometric approval",
                    detail: "Without your Face ID, no funds can move."
                )
            } header: {
                Text("Limits in effect")
            }
            .listRowBackground(Brand.surface)
        }
        .listStyle(.insetGrouped)
        .energeticSurface()
        .navigationTitle("Confirm")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            PrimaryActionBar(
                title: "Approve via Face ID",
                systemImage: "faceid",
                caption: "You'll be taken to a Prava-hosted approval page."
            ) {
                model.presentApproval()
            }
        }
        .fullScreenCover(isPresented: $model.isPresentingApproval) {
            PravaApprovalView(report: report)
        }
    }
}

struct SelectionSummaryRow: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 17))
                .foregroundStyle(Brand.seal)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}

struct MandateGuaranteeRow: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 17))
                .foregroundStyle(Brand.seal)
                .frame(width: 24)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.medium))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}
