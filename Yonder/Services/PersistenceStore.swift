//
//  PersistenceStore.swift
//  Yonder — Provenance
//
//  Real on-disk persistence for the state that must survive an app kill or
//  crash during a demo: watchlists and the audit log ("proof of what
//  happened"), plus shipping-address labels and which saved card was last
//  selected. Deliberately NOT persisted: in-flight navigation (`path`), the
//  active checkout session (Prava sessions expire in ~15 minutes anyway, so
//  resuming a stale one after a relaunch would be misleading), resolved
//  card art (cheap to re-fetch), and the saved-card list itself — that's
//  real Prava data, always re-fetched live via `GET /v1/listCards` rather
//  than cached, so a removed or expired card never lingers in a stale file.
//
//  Plain JSON file in Application Support, not UserDefaults — this data can
//  grow past what UserDefaults is meant to hold, and a dedicated file is
//  trivial to inspect/delete by hand while debugging.
//

import Foundation

struct PersistedState: Codable {
    var watchlists: [Watchlist]
    var auditEvents: [AuditEvent]
    var selectedPaymentMethodID: String?
    var shippingAddresses: [ShippingAddress]
}

enum PersistenceStore {

    private static let fileName = "yonder_state.json"

    private static var fileURL: URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(fileName)
    }

    /// Returns `nil` on first launch, corrupt data, or a missing directory —
    /// callers fall back to seed data. A bad persisted file is a reason to
    /// start fresh, not a reason to crash.
    static func load() -> PersistedState? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(PersistedState.self, from: data)
    }

    static func save(_ state: PersistedState) {
        guard let url = fileURL else { return }
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
