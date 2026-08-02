//
//  AuditLogView.swift
//  Yonder — Provenance
//
//  Frame 10. Zero decorative accents. This is an evidence surface — if it
//  feels like marketing material, it's lost its purpose.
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

    private var log: some View {
        List {
            Section {
                ForEach(model.auditEvents) { event in
                    AuditRow(event: event)
                }
            } footer: {
                Text("Every event is logged in order: listing found, verification result, whether a Prava session was created, and the checkout result.")
            }
            .listRowBackground(Brand.surface)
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
                    .font(.system(size: 17))
                    .foregroundStyle(accent)
                    .frame(width: 24)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title)
                        .font(.subheadline.weight(.medium))
                    Text(event.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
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
