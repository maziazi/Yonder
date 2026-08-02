//
//  PushNotificationManager.swift
//  Yonder — Provenance
//
//  Real APNs, not local notifications: requests permission, registers for a
//  device token, and hands that token to the backend so it can push when a
//  checkout flow reaches completed/failed (see sessionStore.ts's
//  runFulfillment + apnsClient.ts). Requires the Push Notifications
//  capability + a signing team enabled in Xcode, and only ever gets a real
//  token on a physical device — the Simulator can't complete APNs
//  registration against Apple's servers.
//

import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self

        Task {
            let granted = (try? await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            guard granted else { return }
            await MainActor.run { application.registerForRemoteNotifications() }
        }

        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { try? await BackendClient.shared.registerDeviceToken(token) }
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        // Expected on Simulator (no real APNs token available there) — not
        // worth surfacing to the user, this only matters for a physical-device demo.
        print("APNs registration failed: \(error.localizedDescription)")
    }

    /// Shows the banner even while Yonder is already open — the most likely
    /// case right after a checkout, since the user is watching the 4-step
    /// progress screen when the push arrives.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }
}
