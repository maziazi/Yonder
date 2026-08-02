import Foundation

protocol PlannerClient: Sendable {
    func proposeInitialPlan(brief: TripBrief, catalogue: Catalogue) async throws -> Plan
    func repairPlan(previous: Plan, issues: [ValidationIssue], brief: TripBrief, catalogue: Catalogue) async throws -> Plan
}

/// Deterministic stand-in for the real OpenAI-backed planner
/// (`HTTPPlannerClient` — the app's actual default). Used only by SwiftUI
/// Previews and anything that needs a planner without a backend reachable:
/// it reproduces the same reject → repair beat the product is built around,
/// but works for whichever destination's catalogue it's given rather than
/// assuming Yogyakarta specifically.
actor MockPlanner: PlannerClient {
    var latency: Duration

    init(latency: Duration = .milliseconds(650)) {
        self.latency = latency
    }

    func proposeInitialPlan(brief: TripBrief, catalogue: Catalogue) async throws -> Plan {
        try await Task.sleep(for: latency)
        guard let anchor = catalogue.items.first(where: { $0.kind == .stay }) else {
            return Plan(version: 1, items: [])
        }
        // The showcase draft: the two priciest non-stay items, picked for
        // quality of experience rather than cost — a plausible first mistake
        // for a planner optimising on curation, not budget.
        let showcase = catalogue.items
            .filter { $0.id != anchor.id }
            .sorted { $0.price > $1.price }
            .prefix(2)
        return schedule([anchor] + showcase, brief: brief, version: 1)
    }

    func repairPlan(
        previous: Plan,
        issues: [ValidationIssue],
        brief: TripBrief,
        catalogue: Catalogue
    ) async throws -> Plan {
        try await Task.sleep(for: latency)

        var currentIDs = previous.items.map(\.skuID)
        let anchorID = catalogue.items.first(where: { $0.kind == .stay })?.id

        if issues.contains(where: { $0.kind == .overBudgetCap }) {
            let swappable = currentIDs
                .filter { $0 != anchorID }
                .compactMap(catalogue.item(id:))

            if let priciest = swappable.max(by: { $0.price < $1.price }) {
                let unused = catalogue.items
                    .filter { !currentIDs.contains($0.id) }
                    .sorted { $0.price < $1.price }

                currentIDs.removeAll { $0 == priciest.id }
                if let replacement = unused.first {
                    currentIDs.append(replacement.id)
                }
                // If nothing is left to substitute, dropping the priciest
                // item still helps: fewer, cheaper items beats staying rejected.
            }
        }

        let items = currentIDs.compactMap(catalogue.item(id:))
        return schedule(items, brief: brief, version: previous.version + 1)
    }

    // MARK: - Scheduling

    /// Places stays on day 1 at their natural check-in time, then lays out
    /// same-day items across the trip's days, skipping a day if the item's
    /// natural window would clash with something already placed there.
    private func schedule(_ items: some Collection<CatalogueItem>, brief: TripBrief, version: Int) -> Plan {
        var occupied: [Int: [(start: Int, end: Int)]] = [:]
        var planItems: [PlanItem] = []
        let days = max(1, brief.days)

        for item in items.sorted(by: { $0.earliestStart < $1.earliestStart }) {
            if item.spansOvernight {
                planItems.append(PlanItem(
                    skuID: item.id, day: 1, startMinutes: item.earliestStart,
                    reason: reason(for: item, brief: brief)
                ))
                continue
            }

            let window = (item.earliestStart, item.earliestStart + item.durationMinutes)
            var placedDay = 1
            for day in 1...days {
                let clashes = (occupied[day] ?? []).contains { existing in
                    window.0 < existing.end && existing.start < window.1
                }
                if !clashes {
                    placedDay = day
                    occupied[day, default: []].append(window)
                    break
                }
            }
            planItems.append(PlanItem(
                skuID: item.id, day: placedDay, startMinutes: item.earliestStart,
                reason: reason(for: item, brief: brief)
            ))
        }

        return Plan(version: version, items: planItems)
    }

    /// This is the "planner talking," so it reads as curation (per
    /// DESIGN_PROMPT: rendered in serif in the UI), not a spec sheet —
    /// but generic across any destination, since this mock no longer
    /// assumes Yogyakarta's specific SKUs.
    private func reason(for item: CatalogueItem, brief: TripBrief) -> String {
        guard item.tags.contains(brief.preference) else { return item.localNote }
        return "Matches your \(brief.preference.rawValue.lowercased()) interest — \(item.localNote)"
    }
}
