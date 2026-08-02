//
//  DeviceIdentity.swift
//  Yonder — Provenance
//
//  A stable anonymous customer id for this install — no login, no account
//  system. Generated once, stored in Keychain (not UserDefaults) because it
//  needs to survive more than just app relaunch: Keychain items outlive a
//  full delete-and-reinstall, which is the one case that actually matters
//  here — losing this id means Prava treats the device as a brand-new
//  customer and the saved card "disappears" even though it's still sitting
//  in Prava's vault under the old id.
//
//  This id is sent to the backend as `customerId` on every call that touches
//  Prava's customer-scoped state (session creation, listCards) — the backend
//  no longer hardcodes one shared demo identity for every install.
//

import Foundation
import Security

enum DeviceIdentity {
    private static let service = "app.yonder.deviceIdentity"
    private static let account = "customerId"

    /// Reads the existing id, or generates + persists a new one on first call.
    static func customerId() -> String {
        if let existing = read() { return existing }
        let generated = "dev_\(UUID().uuidString.lowercased())"
        save(generated)
        return generated
    }

    private static func read() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func save(_ value: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        // Delete-then-add rather than update — simpler and this only ever
        // runs once per install (the read() above short-circuits after that).
        SecItemDelete(query as CFDictionary)
        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status != errSecSuccess {
            // Keychain writes essentially never fail on a real device: no
            // disk-full case, no permission prompt. Logging beats a fatal
            // crash — worst case this generates a fresh id next launch too.
            print("DeviceIdentity: failed to save to Keychain, status \(status)")
        }
    }
}
