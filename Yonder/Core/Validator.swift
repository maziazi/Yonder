import Foundation

/// The deterministic validator.
///
/// This contains **zero AI**. It is the part of the product that makes the
/// agent's plan trustworthy: the planner proposes, this rejects and forces a
/// repair. Pure functions only, so it can be unit tested and so its verdict is
/// identical every run — which matters when it is shown on camera.
enum Validator {

    /// Item-count rule lives here, not in the JSON schema: OpenAI structured
    /// outputs with `strict: true` does not support minItems/maxItems.
    static let allowedItemCount = 2...3

    static func validate(
        plan: Plan,
        brief: TripBrief,
        catalogue: Catalogue
    ) -> ValidationResult {
        var issues: [ValidationIssue] = []

        issues.append(contentsOf: checkItemCount(plan))
        issues.append(contentsOf: checkKnownSKUs(plan, catalogue: catalogue))

        // Remaining checks need resolved SKUs; skip them if any id is unknown
        // so the traveller sees the root cause rather than a cascade.
        if issues.contains(where: { $0.kind == .unknownSKU }) {
            return .rejected(issues)
        }

        issues.append(contentsOf: checkDays(plan, brief: brief))
        issues.append(contentsOf: checkOperatingWindows(plan, catalogue: catalogue))
        issues.append(contentsOf: checkTimeClashes(plan, catalogue: catalogue))
        issues.append(contentsOf: checkBudget(plan, brief: brief, catalogue: catalogue))

        return issues.isEmpty ? .passed(plan) : .rejected(issues)
    }

    // MARK: - Individual rules

    private static func checkItemCount(_ plan: Plan) -> [ValidationIssue] {
        guard !allowedItemCount.contains(plan.items.count) else { return [] }
        return [ValidationIssue(
            kind: .itemCountOutOfRange,
            message: "A trip needs \(allowedItemCount.lowerBound)–\(allowedItemCount.upperBound) bookings. This plan has \(plan.items.count)."
        )]
    }

    private static func checkKnownSKUs(_ plan: Plan, catalogue: Catalogue) -> [ValidationIssue] {
        let valid = catalogue.validIDs
        return plan.items
            .filter { !valid.contains($0.skuID) }
            .map { item in
                ValidationIssue(
                    kind: .unknownSKU,
                    message: "“\(item.skuID)” is not something this storefront sells."
                )
            }
    }

    private static func checkDays(_ plan: Plan, brief: TripBrief) -> [ValidationIssue] {
        plan.items
            .filter { $0.day < 1 || $0.day > brief.days }
            .map { item in
                ValidationIssue(
                    kind: .dayOutOfRange,
                    message: "Scheduled on day \(item.day) of a \(brief.days)-day trip."
                )
            }
    }

    private static func checkOperatingWindows(_ plan: Plan, catalogue: Catalogue) -> [ValidationIssue] {
        plan.items.compactMap { item in
            guard let sku = catalogue.item(id: item.skuID) else { return nil }

            if sku.spansOvernight {
                // latestBoundary is a check-in/pickup cutoff for the START
                // time here, not an end-of-stay time — the stay or rental
                // is expected to run past midnight, so there is nothing to
                // check about when it finishes.
                guard item.startMinutes < sku.earliestStart || item.startMinutes > sku.latestBoundary else { return nil }
                return ValidationIssue(
                    kind: .outsideOperatingWindow,
                    message: "\(sku.title) can't start at \(clock(item.startMinutes)) — check-in runs \(clock(sku.earliestStart))–\(clock(sku.latestBoundary))."
                )
            }

            let end = item.startMinutes + sku.durationMinutes
            guard item.startMinutes < sku.earliestStart || end > sku.latestBoundary else { return nil }
            return ValidationIssue(
                kind: .outsideOperatingWindow,
                message: "\(sku.title) can't run at \(clock(item.startMinutes)) — it operates \(clock(sku.earliestStart))–\(clock(sku.latestBoundary))."
            )
        }
    }

    private static func checkTimeClashes(_ plan: Plan, catalogue: Catalogue) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []

        // Stays occupy a room, not the traveller's day — they can't clash.
        let scheduled = plan.items.compactMap { item -> (PlanItem, CatalogueItem)? in
            guard let sku = catalogue.item(id: item.skuID), sku.kind != .stay else { return nil }
            return (item, sku)
        }

        for dayGroup in Dictionary(grouping: scheduled, by: { $0.0.day }).values {
            let sorted = dayGroup.sorted { $0.0.startMinutes < $1.0.startMinutes }
            for (earlier, later) in zip(sorted, sorted.dropFirst()) {
                let earlierEnd = earlier.0.startMinutes + earlier.1.durationMinutes
                guard earlierEnd > later.0.startMinutes else { continue }
                issues.append(ValidationIssue(
                    kind: .timeClash,
                    message: "\(earlier.1.title) runs until \(clock(earlierEnd)), but \(later.1.title) starts at \(clock(later.0.startMinutes))."
                ))
            }
        }
        return issues
    }

    private static func checkBudget(_ plan: Plan, brief: TripBrief, catalogue: Catalogue) -> [ValidationIssue] {
        let total = plan.total(using: catalogue)
        guard total > brief.budgetCap else { return [] }
        let over = total - brief.budgetCap
        return [ValidationIssue(
            kind: .overBudgetCap,
            message: "Total is \(total.formatted) — \(over.formatted) over the \(brief.budgetCap.formatted) cap."
        )]
    }

    // MARK: - Helpers

    /// 240 -> "04:00". Kept here so validator messages and UI agree.
    static func clock(_ minutesFromMidnight: Int) -> String {
        let normalised = ((minutesFromMidnight % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", normalised / 60, normalised % 60)
    }
}
