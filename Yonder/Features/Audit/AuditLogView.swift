//
//  AuditLogView.swift
//  Yonder — Provenance
//
//  Frame 10. Zero decorative accents. This is an evidence surface — if it
//  feels like marketing material, it's lost its purpose.
//
//  Grouped by card: the card name is a plain section header (always
//  visible, not a disclosure toggle), and every event for that card is a
//  separate row underneath it, each independently expandable to its own
//  detail — "Listing found", "Transaction blocked", "Verification passed"
//  etc. can all sit under the same card without repeating its name.
//

import SwiftUI

struct AuditLogView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            Group {
                if model.auditEvents.isEmpty {
                    emptyState
                } else {
                    log
                }
            }
            .navigationTitle("History")
        }
    }

    /// Events grouped by card, most-recently-active card first. `auditEvents`
    /// is already newest-first, so the first time a card name is seen while
    /// walking it is that card's most recent event — used both to order the
    /// groups and to keep each group's own events newest-first too.
    private var groupedEvents: [(cardName: String, events: [AuditEvent])] {
        var order: [String] = []
        var buckets: [String: [AuditEvent]] = [:]
        for event in model.auditEvents {
            if buckets[event.cardName] == nil {
                order.append(event.cardName)
            }
            buckets[event.cardName, default: []].append(event)
        }
        return order.map { (cardName: $0, events: buckets[$0] ?? []) }
    }

    private var log: some View {
        List {
            ForEach(groupedEvents, id: \.cardName) { group in
                Section {
                    ForEach(group.events) { event in
                        AuditRow(event: event)
                    }
                } header: {
                    Text(group.cardName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .textCase(nil)
                }
                .listRowBackground(Brand.surface)
            }
        }
        .listStyle(.insetGrouped)
        // Zero decorative accents — this is an archive surface, not an energetic moment.
        .energeticSurface(accent: .clear)
    }

    private var emptyState: some View {
        ContentUnavailableView(
            "No events yet",
            systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90",
            description: Text("Entries appear automatically once the agent finds a listing and runs verification.")
        )
    }
}

/// One event row, nested under its card's section header. The label is just
/// the event type + timestamp — the card name already lives one level up.
struct AuditRow: View {
    let event: AuditEvent
    @State private var isExpanded = false

    private var accent: Color {
        switch event.kind {
        case .verificationBlocked: Brand.guardrail
        case .verificationPassed, .checkoutCompleted: Brand.seal
        default: .secondary
        }
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 8) {
                // The event's own one-line summary (price, failure reason,
                // transaction number, etc.).
                VStack(alignment: .leading, spacing: 1) {
                    Text("Summary")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    Text(event.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ForEach(event.details) { detail in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(detail.key)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                        Text(detail.value)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
            .padding(.bottom, 2)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: event.kind.symbol)
                    .font(.system(size: 15))
                    .foregroundStyle(accent)
                    .frame(width: 20)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title)
                        .font(.subheadline.weight(.medium))
                    Text(event.timestamp.formatted(date: .omitted, time: .standard))
                        .font(.caption2.monospaced())
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.vertical, 4)
            .frame(minHeight: 44)
        }
        .tint(.secondary)
    }
}
