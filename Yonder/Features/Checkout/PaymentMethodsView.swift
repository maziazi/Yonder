//
//  PaymentMethodsView.swift
//  Yonder — Provenance
//
//  Real saved cards from Prava (`GET /v1/listCards`), fetched fresh every
//  time this screen appears. Picking one here sets `card.card_id` on the
//  next session Prava creates (see PravaApprovalView.createSession) — this
//  genuinely selects the funding source, it's not a cosmetic label. Cards
//  themselves can only be added by connecting one on Prava's own hosted
//  page during an approval; there's no "Add Card" form here, because a
//  form would mean asking for a real number, which this app never does.
//

import SwiftUI

struct PaymentMethodsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        content
            .listStyle(.insetGrouped)
            .energeticSurface()
            .navigationTitle("Payment Methods")
            .navigationBarTitleDisplayMode(.inline)
            .task { await model.loadPaymentMethods() }
            .refreshable { await model.loadPaymentMethods() }
    }

    @ViewBuilder
    private var content: some View {
        if model.isLoadingPaymentMethods, model.paymentMethods.isEmpty {
            List {
                ProgressView("Loading your cards…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .listRowBackground(Color.clear)
            }
        } else if let error = model.paymentMethodsError, model.paymentMethods.isEmpty {
            List {
                Section {
                    VStack(spacing: 10) {
                        Image(systemName: "wifi.slash")
                            .font(.system(size: 32))
                            .foregroundStyle(.secondary)
                        Text("Couldn't load your cards")
                            .font(.subheadline.weight(.semibold))
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Try Again") {
                            Task { await model.loadPaymentMethods() }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Brand.seal)
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .listRowBackground(Color.clear)
                }
            }
        } else if model.paymentMethods.isEmpty {
            List {
                Section {
                    VStack(spacing: 10) {
                        Image(systemName: "creditcard")
                            .font(.system(size: 32))
                            .foregroundStyle(.secondary)
                        Text("No cards connected yet")
                            .font(.subheadline.weight(.semibold))
                        Text("Cards are connected securely on Prava's own approval page, the first time you approve a payment with Face ID — there's no form to fill in here.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .listRowBackground(Color.clear)
                }
            }
        } else {
            List {
                Section {
                    ForEach(model.paymentMethods) { method in
                        Button {
                            model.selectPaymentMethod(method)
                        } label: {
                            PaymentMethodRow(method: method, isSelected: method.id == model.selectedPaymentMethodID)
                        }
                        .buttonStyle(.plain)
                    }
                } footer: {
                    Text("These are the real cards connected to your Prava account. Picking one here selects which card Prava charges — the full number and CVV stay with Prava and are never seen by this app.")
                }
            }
        }
    }
}

private struct PaymentMethodRow: View {
    let method: PaymentMethod
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "creditcard.fill")
                .font(.system(size: 20))
                .foregroundStyle(Brand.seal)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(method.brand)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("\(method.maskedNumber) · exp \(method.expiryLabel)")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Brand.seal)
            }
        }
        .padding(.vertical, 4)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
