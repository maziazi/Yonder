//
//  ContentView.swift
//  Yonder
//
//  Created by Muhamad Azis on 01/08/26.
//

import SwiftUI

/// Root of the pipeline. Owns the one `TripViewModel` for the whole app
/// (single session, no accounts — per AGENTS.md) and turns its `phase` into
/// navigation: Intake is the root, Plan Preview hosts its own sub-states
/// (composing/repairing/preview/empty/failure) and presents Approval as a
/// sheet, and Execution + Trace is pushed once a mandate exists.
struct ContentView: View {
    @State private var viewModel = TripViewModel()
    @State private var path: [Route] = []
    #if DEBUG
    @State private var debugAutoPresentApproval = false
    #else
    private let debugAutoPresentApproval = false
    #endif

    private enum Route: Hashable { case execution }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if case .intake = viewModel.phase {
                    IntakeView(viewModel: viewModel)
                } else {
                    PlanPreviewView(viewModel: viewModel, showApprovalInitially: debugAutoPresentApproval)
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .execution:
                    ExecutionTraceView(viewModel: viewModel)
                }
            }
        }
        .tint(Color.yonderAccent)
        .onChange(of: isExecutionPhase) { _, isExecution in
            if isExecution, path.isEmpty {
                path.append(.execution)
            } else if !isExecution, !path.isEmpty {
                path.removeAll()
            }
        }
        #if DEBUG
        .onAppear(perform: seedDebugScreenIfRequested)
        #endif
    }

    #if DEBUG
    /// QA-only: `xcrun simctl launch <device> <bundle-id> --preview-screen <name>`
    /// jumps straight to a canned state, so every screen (including ones
    /// several async steps deep, like the validator-repair beat) can be
    /// screenshotted without scripting real taps. Never runs outside DEBUG.
    private func seedDebugScreenIfRequested() {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--preview-screen"), index + 1 < args.count else { return }
        let catalogue = viewModel.catalogue
        let brief = viewModel.brief

        switch args[index + 1] {
        case "draft":
            let plan = Plan(version: 1, items: [
                PlanItem(skuID: "stay_kaliurang_homestay", day: 1, startMinutes: 14 * 60, reason: "Anchors the trip on the Merapi slope, a short walk from tomorrow's pickup point."),
                PlanItem(skuID: "act_merapi_jeep_sunrise", day: 2, startMinutes: 4 * 60, reason: "The earliest departure on the mountain — matches wanting the sunrise, not just the summit."),
                PlanItem(skuID: "act_prambanan_dusk", day: 1, startMinutes: 16 * 60, reason: "Fits your culture interest and leaves the afternoon open.")
            ])
            viewModel.debugSeed(phase: .previewDraft(plan))

        case "repairing":
            let plan = Plan(version: 1, items: [
                PlanItem(skuID: "stay_kaliurang_homestay", day: 1, startMinutes: 14 * 60, reason: "Anchors the trip on the Merapi slope, a short walk from tomorrow's pickup point."),
                PlanItem(skuID: "act_merapi_jeep_sunrise", day: 2, startMinutes: 4 * 60, reason: "The earliest departure on the mountain — matches wanting the sunrise, not just the summit."),
                PlanItem(skuID: "act_prambanan_dusk", day: 1, startMinutes: 16 * 60, reason: "Fits your culture interest and leaves the afternoon open.")
            ])
            let issues = Validator.validate(plan: plan, brief: brief, catalogue: catalogue).issues
            viewModel.debugSeed(phase: .repairing(previous: plan, issues: issues))

        case "final":
            let plan = Plan(version: 2, items: [
                PlanItem(skuID: "stay_kaliurang_homestay", day: 1, startMinutes: 14 * 60, reason: "Anchors the trip on the Merapi slope, a short walk from tomorrow's pickup point."),
                PlanItem(skuID: "act_kotagede_silver", day: 2, startMinutes: 9 * 60, reason: "A quieter, better-value culture stop once the morning jeep didn't fit the cap."),
                PlanItem(skuID: "act_prambanan_dusk", day: 1, startMinutes: 16 * 60, reason: "Fits your culture interest and leaves the afternoon open.")
            ])
            viewModel.debugSeed(
                phase: .previewFinal(plan),
                adjustmentNote: "Plan adjusted: swapped Merapi jeep sunrise for Kotagede silver workshop to fit your cap."
            )

        case "cannotFit":
            viewModel.debugSeed(phase: .cannotFit(cheapestPossible: Money(dollars: 55)))

        case "approval":
            let plan = Plan(version: 2, items: [
                PlanItem(skuID: "stay_kaliurang_homestay", day: 1, startMinutes: 14 * 60, reason: ""),
                PlanItem(skuID: "act_kotagede_silver", day: 2, startMinutes: 9 * 60, reason: ""),
                PlanItem(skuID: "act_prambanan_dusk", day: 1, startMinutes: 16 * 60, reason: "")
            ])
            viewModel.debugSeed(phase: .previewFinal(plan))
            debugAutoPresentApproval = true

        case "executing":
            let mandate = Mandate(id: "mock_mdt_preview", cap: Money(dollars: 100), remaining: Money(dollars: 35), merchantName: "Yonder Trips")
            let purchases = [
                PurchaseRecord(id: "1", skuID: "stay_kaliurang_homestay", title: "Kaliurang homestay", amount: Money(dollars: 40), status: .charged(transactionID: "mock_txn_001")),
                PurchaseRecord(id: "2", skuID: "act_prambanan_dusk", title: "Prambanan at dusk", amount: Money(dollars: 35), status: .pending),
                PurchaseRecord(id: "3", skuID: "act_kotagede_silver", title: "Kotagede silver workshop", amount: Money(dollars: 25), status: .pending)
            ]
            let trace: [TraceEvent] = [
                TraceEvent(kind: .mandateCreated, summary: "Mandate created", detail: "\(mandate.cap.formatted) cap · Yonder Storefront", isSimulated: true),
                TraceEvent(kind: .chargeApproved, summary: "Kaliurang homestay · $40.00", detail: "one-time · merchant-scoped")
            ]
            viewModel.debugSeed(phase: .executing, mandate: mandate, purchases: purchases, trace: trace)

        case "finished":
            let mandate = Mandate(id: "mock_mdt_preview", cap: Money(dollars: 100), remaining: Money(dollars: 0), merchantName: "Yonder Trips")
            let purchases = [
                PurchaseRecord(id: "1", skuID: "stay_kaliurang_homestay", title: "Kaliurang homestay", amount: Money(dollars: 40), status: .charged(transactionID: "mock_txn_001")),
                PurchaseRecord(id: "2", skuID: "act_prambanan_dusk", title: "Prambanan at dusk", amount: Money(dollars: 35), status: .charged(transactionID: "mock_txn_002")),
                PurchaseRecord(id: "3", skuID: "act_kotagede_silver", title: "Kotagede silver workshop", amount: Money(dollars: 25), status: .charged(transactionID: "mock_txn_003")),
                PurchaseRecord(id: "guardrail_demo_trn_scooter_24h", skuID: "trn_scooter_24h", title: "Scooter rental, 24h", amount: Money(dollars: 30), status: .refused(reason: RefusalReason.exceedsMandateCap.rawValue), isSimulated: true)
            ]
            let trace: [TraceEvent] = [
                TraceEvent(kind: .mandateCreated, summary: "Mandate created", detail: "\(mandate.cap.formatted) cap · Yonder Storefront"),
                TraceEvent(kind: .chargeApproved, summary: "Kaliurang homestay · $40.00", detail: "one-time · merchant-scoped"),
                TraceEvent(kind: .chargeApproved, summary: "Prambanan at dusk · $35.00", detail: "one-time · merchant-scoped"),
                TraceEvent(kind: .chargeApproved, summary: "Kotagede silver workshop · $25.00", detail: "one-time · merchant-scoped"),
                TraceEvent(kind: .chargeRefused, summary: "Scooter rental, 24h · Refused", detail: RefusalReason.exceedsMandateCap.rawValue, isSimulated: true),
                TraceEvent(kind: .executionFinished, summary: "Trip secured · 3 of 3 items purchased")
            ]
            viewModel.debugSeed(phase: .finished, mandate: mandate, purchases: purchases, trace: trace)

        default:
            break
        }
    }
    #endif

    private var isExecutionPhase: Bool {
        switch viewModel.phase {
        case .executing, .finished: true
        default: false
        }
    }
}

#Preview {
    ContentView()
}
