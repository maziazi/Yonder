//
//  ReceiptView.swift
//  Yonder — Provenance
//
//  Frame 9. The peak of the flow. The handbook demands proof of a
//  "completed order," not just success text — so this is shaped like a
//  receipt, not a poster.
//

import SwiftUI

struct ReceiptView: View {
    let receipt: TransactionReceipt
    @Environment(AppModel.self) private var model

    private var listing: Listing { receipt.listing }

    var body: some View {
        List {
            Section {
                VStack(spacing: 6) {
                    SealStamp(size: 104)

                    Text("Transaction Successful")
                        .font(.title2.weight(.bold))

                    Text("The order completed at the merchant — not just a payment session created.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }
                .frame(maxWidth: .infinity)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section {
                VStack(spacing: 0) {
                    receiptLine("Card", listing.cardName)
                    receiptDivider
                    receiptLine("Grade & certificate", "PSA \(listing.grade) · #\(listing.certificateNumber)")
                    receiptDivider
                    receiptLine("Merchant", listing.merchant)
                    receiptDivider
                    receiptLine("Transaction No.", receipt.transactionNumber, isMonospaced: true)
                    receiptDivider
                    receiptLine("Prava status", receipt.pravaStatus, isMonospaced: true)
                    receiptDivider
                    receiptLine("Time", Self.timestampFormatter.string(from: receipt.settledAt), isMonospaced: true)

                    Rectangle()
                        .fill(.quaternary)
                        .frame(height: 1)
                        .padding(.vertical, 10)

                    HStack {
                        Text("Total paid")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(listing.price.usd)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Brand.seal)
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Receipt")
            } footer: {
                Text("The virtual card has been destroyed. This number can never be charged again by anyone.")
            }
            .listRowBackground(Brand.surface)

            Section {
                NavigationLink {
                    VerificationPassView(report: receipt.report)
                } label: {
                    Label("View full verification report", systemImage: "doc.text.magnifyingglass")
                }
                .frame(minHeight: 44)
            }
            .listRowBackground(Brand.surface)
        }
        .listStyle(.insetGrouped)
        .energeticSurface()
        .navigationTitle("Done")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .safeAreaInset(edge: .bottom) {
            PrimaryActionBar(title: "Back to Watchlist") {
                model.returnToWatchlist()
            }
        }
    }

    private func receiptLine(_ key: String, _ value: String, isMonospaced: Bool = false) -> some View {
        HStack(alignment: .top) {
            Text(key)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 16)
            Text(value)
                .font(isMonospaced ? .subheadline.monospaced() : .subheadline)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 7)
    }

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "MMM d, yyyy 'at' HH:mm:ss"
        return formatter
    }()

    private var receiptDivider: some View {
        Rectangle()
            .fill(.quaternary)
            .frame(height: 0.5)
    }
}
