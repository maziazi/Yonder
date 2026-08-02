import Testing
import Foundation
@testable import Yonder

/// The validator is the product differentiator, so it is the part that gets
/// real tests. Every rule here corresponds to a rejection the traveller can
/// actually see happen on screen.
@Suite("Validator")
struct ValidatorTests {

    let catalogue = Catalogue.yogyakarta
    let brief = TripBrief(
        destination: "Yogyakarta",
        days: 2,
        budgetCap: Money(dollars: 150),
        preference: .culture
    )

    /// A plan that should pass cleanly: stay + one morning activity + transport.
    private func validPlan() -> Plan {
        Plan(version: 1, items: [
            PlanItem(skuID: "stay_kaliurang_homestay", day: 1, startMinutes: 14 * 60,
                     reason: "Base on the slope so the 04:00 jeep pickup is a short walk."),
            PlanItem(skuID: "act_merapi_jeep_sunrise", day: 2, startMinutes: 4 * 60,
                     reason: "Earliest departure — the summit clouds over by 07:30."),
            PlanItem(skuID: "trn_scooter_24h", day: 1, startMinutes: 8 * 60,
                     reason: "The Kaliurang road has no reliable ride-hailing after dark.")
        ])
    }

    @Test("A well-formed plan passes")
    func validPlanPasses() {
        let result = Validator.validate(plan: validPlan(), brief: brief, catalogue: catalogue)
        guard case .passed = result else {
            Issue.record("Expected pass, got issues: \(result.issues.map(\.message))")
            return
        }
    }

    @Test("Rejects a plan over the budget cap")
    func rejectsOverBudget() {
        // 40 + 50 + 35 = 125, cap it at 100 so it must fail.
        let tightBrief = TripBrief(destination: "Yogyakarta", days: 2,
                                   budgetCap: Money(dollars: 100), preference: .culture)
        let plan = Plan(version: 1, items: [
            PlanItem(skuID: "stay_kaliurang_homestay", day: 1, startMinutes: 14 * 60, reason: ""),
            PlanItem(skuID: "act_merapi_jeep_sunrise", day: 2, startMinutes: 4 * 60, reason: ""),
            PlanItem(skuID: "act_prambanan_dusk", day: 1, startMinutes: 16 * 60, reason: "")
        ])

        let result = Validator.validate(plan: plan, brief: tightBrief, catalogue: catalogue)
        #expect(result.issues.contains { $0.kind == .overBudgetCap })
    }

    @Test("Rejects two activities that overlap on the same day")
    func rejectsTimeClash() {
        // Silver workshop 09:00–12:00 vs Prambanan starting 11:00 the same day.
        let plan = Plan(version: 1, items: [
            PlanItem(skuID: "act_kotagede_silver", day: 1, startMinutes: 9 * 60, reason: ""),
            PlanItem(skuID: "act_prambanan_dusk", day: 1, startMinutes: 11 * 60, reason: ""),
            PlanItem(skuID: "trn_scooter_24h", day: 1, startMinutes: 8 * 60, reason: "")
        ])

        let result = Validator.validate(plan: plan, brief: brief, catalogue: catalogue)
        #expect(result.issues.contains { $0.kind == .timeClash })
    }

    @Test("A stay never clashes with a daytime activity")
    func stayDoesNotClash() {
        // Homestay occupies 14:00–02:00 but must not conflict with anything.
        let plan = Plan(version: 1, items: [
            PlanItem(skuID: "stay_kaliurang_homestay", day: 1, startMinutes: 14 * 60, reason: ""),
            PlanItem(skuID: "act_prambanan_dusk", day: 1, startMinutes: 16 * 60, reason: "")
        ])

        let result = Validator.validate(plan: plan, brief: brief, catalogue: catalogue)
        #expect(!result.issues.contains { $0.kind == .timeClash })
    }

    @Test("Rejects an activity scheduled outside its operating window")
    func rejectsOutsideWindow() {
        // Jeep sunrise starts 04:00–09:00; 13:00 is impossible.
        let plan = Plan(version: 1, items: [
            PlanItem(skuID: "act_merapi_jeep_sunrise", day: 1, startMinutes: 13 * 60, reason: ""),
            PlanItem(skuID: "trn_scooter_24h", day: 1, startMinutes: 8 * 60, reason: "")
        ])

        let result = Validator.validate(plan: plan, brief: brief, catalogue: catalogue)
        #expect(result.issues.contains { $0.kind == .outsideOperatingWindow })
    }

    @Test("Rejects a SKU the storefront does not sell")
    func rejectsUnknownSKU() {
        let plan = Plan(version: 1, items: [
            PlanItem(skuID: "act_borobudur_hot_air_balloon", day: 1, startMinutes: 6 * 60, reason: ""),
            PlanItem(skuID: "trn_scooter_24h", day: 1, startMinutes: 8 * 60, reason: "")
        ])

        let result = Validator.validate(plan: plan, brief: brief, catalogue: catalogue)
        #expect(result.issues.contains { $0.kind == .unknownSKU })
    }

    @Test("Rejects a day number outside the trip length")
    func rejectsDayOutOfRange() {
        let plan = Plan(version: 1, items: [
            PlanItem(skuID: "act_kotagede_silver", day: 5, startMinutes: 9 * 60, reason: ""),
            PlanItem(skuID: "trn_scooter_24h", day: 1, startMinutes: 8 * 60, reason: "")
        ])

        let result = Validator.validate(plan: plan, brief: brief, catalogue: catalogue)
        #expect(result.issues.contains { $0.kind == .dayOutOfRange })
    }

    @Test("Rejects a plan with too few or too many bookings", arguments: [1, 4])
    func rejectsItemCount(count: Int) {
        let ids = ["stay_kaliurang_homestay", "trn_scooter_24h", "act_kotagede_silver", "act_prambanan_dusk"]
        let items = ids.prefix(count).enumerated().map { index, id in
            PlanItem(skuID: id, day: 1, startMinutes: (8 + index * 4) * 60, reason: "")
        }

        let result = Validator.validate(plan: Plan(version: 1, items: Array(items)),
                                        brief: brief, catalogue: catalogue)
        #expect(result.issues.contains { $0.kind == .itemCountOutOfRange })
    }

    @Test("Clock formatting matches what the UI shows")
    func clockFormatting() {
        #expect(Validator.clock(4 * 60) == "04:00")
        #expect(Validator.clock(16 * 60 + 30) == "16:30")
        #expect(Validator.clock(0) == "00:00")
    }
}

@Suite("Money")
struct MoneyTests {

    @Test("API amount uses the exact string shape Prava expects")
    func apiAmountShape() {
        #expect(Money(dollars: 120).apiAmount == "120.00")
        #expect(Money(minorUnits: 4050).apiAmount == "40.50")
        #expect(Money(minorUnits: 5).apiAmount == "0.05")
    }

    @Test("Arithmetic stays exact in minor units")
    func arithmetic() {
        let total = Money(dollars: 40) + Money(dollars: 50) + Money(dollars: 30)
        #expect(total.minorUnits == 12_000)
        #expect((Money(dollars: 150) - total).minorUnits == 3_000)
    }
}

@Suite("MockPravaClient")
struct MockPravaClientTests {

    @Test("Charges reduce the remaining cap")
    func chargesReduceRemaining() async throws {
        let client = MockPravaClient(latency: .zero)
        let mandate = try await client.confirmApproval(sessionID: "s")

        let outcome = try await client.charge(
            mandateID: mandate.id, amount: Money(dollars: 40),
            reference: "ref-1", description: "Homestay"
        )

        guard case .approved(_, let remaining) = outcome else {
            Issue.record("Expected approval")
            return
        }
        #expect(remaining.minorUnits == mandate.cap.minorUnits - 4_000)
    }

    @Test("A charge above the remaining cap is refused, not silently allowed")
    func refusesOverCap() async throws {
        let client = MockPravaClient(latency: .zero)
        let mandate = try await client.confirmApproval(sessionID: "s")

        let outcome = try await client.charge(
            mandateID: mandate.id, amount: Money(dollars: 500),
            reference: "ref-big", description: "Too much"
        )

        guard case .refused(let reason, _) = outcome else {
            Issue.record("Expected refusal")
            return
        }
        #expect(reason == .exceedsMandateCap)
    }

    @Test("The same reference never charges twice")
    func idempotency() async throws {
        let client = MockPravaClient(latency: .zero)
        let mandate = try await client.confirmApproval(sessionID: "s")

        _ = try await client.charge(mandateID: mandate.id, amount: Money(dollars: 40),
                                    reference: "same-ref", description: "Homestay")
        _ = try await client.charge(mandateID: mandate.id, amount: Money(dollars: 40),
                                    reference: "same-ref", description: "Homestay")

        let remaining = await client.remaining(for: mandate.id)
        #expect(remaining?.minorUnits == mandate.cap.minorUnits - 4_000)
    }
}
