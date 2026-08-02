//
//  AddWatchlistSheet.swift
//  Yonder — Provenance
//
//  Frame 1. A sheet, not a push: a focused, self-contained task that can
//  be cancelled without leaving the dashboard context.
//

import SwiftUI

struct AddWatchlistSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var cardName: String
    @State private var minimumGrade: MinimumGrade = .nine
    @State private var maximumPrice: Int
    @State private var scenario: DemoScenario = .authentic

    @FocusState private var isNameFocused: Bool

    /// If coming from the Marketplace tab, name & price are already filled
    /// in from the tapped listing — the user just adjusts criteria instead
    /// of typing from scratch.
    init(prefill: MarketplaceListing? = nil) {
        _cardName = State(initialValue: prefill.map { "\($0.cardName) \($0.setName)" } ?? "")
        _maximumPrice = State(initialValue: prefill?.price ?? 350)
    }

    private var canSubmit: Bool {
        !cardName.trimmingCharacters(in: .whitespaces).isEmpty && maximumPrice > 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Charizard Base Set 1999", text: $cardName)
                        .focused($isNameFocused)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                } header: {
                    Text("Card name")
                } footer: {
                    Text("The agent matches listing titles against this name.")
                }

                Section("Criteria") {
                    Picker("Minimum grade", selection: $minimumGrade) {
                        ForEach(MinimumGrade.allCases) { grade in
                            Text(grade.label).tag(grade)
                        }
                    }

                    LabeledContent("Maximum price") {
                        HStack(spacing: 4) {
                            Text("$").foregroundStyle(.secondary)
                            TextField("0", value: $maximumPrice, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                        }
                    }

                    LabeledContent("Merchant", value: Merchant.demo)
                }

                Section {
                    Picker("Verification outcome", selection: $scenario) {
                        Text("Authentic certificate").tag(DemoScenario.authentic)
                        Text("Forged certificate").tag(DemoScenario.forgedCertificate)
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Demo scenario")
                } footer: {
                    Text("Demo-only control. Decides which listing the agent will \u{201c}discover,\u{201d} so the passing path and the blocked path can both be shown in sequence.")
                }
            }
            .navigationTitle("New Watchlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start Monitoring") {
                        model.addWatchlist(
                            cardName: cardName.trimmingCharacters(in: .whitespaces),
                            grade: minimumGrade,
                            maximumPrice: maximumPrice,
                            scenario: scenario
                        )
                        dismiss()
                    }
                    .disabled(!canSubmit)
                    .fontWeight(.semibold)
                }
            }
            .onAppear { isNameFocused = true }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .tint(Brand.seal)
    }
}
