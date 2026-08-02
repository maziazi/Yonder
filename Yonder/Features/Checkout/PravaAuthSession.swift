//
//  PravaAuthSession.swift
//  Yonder — Provenance
//
//  Replaces the plain WKWebView hand-off (PravaWebView) for Prava's hosted
//  approval page. Prava's own page rejects WKWebView for the passkey/Face ID
//  step (it shows "In-app browsers don't support this — Open in Safari"),
//  because WebAuthn platform authenticators aren't available there.
//  ASWebAuthenticationSession is Apple's sanctioned class for exactly this —
//  OAuth/payment flows that need a trusted browser context for WebAuthn —
//  while still presenting as an in-app sheet, not a Safari hand-off.
//
//  The session itself watches for navigation to `callbackURLScheme` and
//  captures it before it ever resolves to anything real, the same role
//  PravaWebView's navigation-interception played, just backed by the OS
//  instead of us reading WKNavigationAction.
//
//  Callback matching uses a custom scheme, not `.https(host:path:)`. The
//  https variant needs an Associated Domains entitlement + a hosted
//  apple-app-site-association file for that host — real infra we don't
//  have for a domain we don't own. Prava's session still gets a valid
//  https callback_url (required server-side, VAL_2001), but this app never
//  actually catches that exact redirect — Prava will navigate to it, the
//  system won't intercept it, and the sheet just keeps showing Prava's own
//  post-approval page. Completion is detected by polling the backend's
//  flow status instead (see PravaApprovalView), not by this callback.
//
//  Because the callback scheme is unused/unreachable on purpose, this
//  session's completion handler will *always* end in a "cancelled" error —
//  there is no redirect it will ever actually match. The user closes it
//  manually (system Cancel button, top-left) once they're done on Prava's
//  page. So `onFinished` fires unconditionally on any termination; the real
//  outcome comes from polling the backend afterward, never from how this
//  sheet closed.
//

import AuthenticationServices
import UIKit

@MainActor
final class PravaAuthSession: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func start(url: URL, onFinished: @escaping () -> Void) {
        let session = ASWebAuthenticationSession(
            url: url,
            callback: .customScheme("yonder-approval-unused")
        ) { [weak self] _, _ in
            self?.session = nil
            onFinished()
        }

        session.presentationContextProvider = self
        // Keep this false: Prava's saved-card lookups on the hosted page rely
        // on a persistent cookie jar across sessions, same as a normal browser.
        session.prefersEphemeralWebBrowserSession = false

        self.session = session
        session.start()
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        // `UIWindow()`'s no-arg init is deprecated in iOS 26 (`init(windowScene:)`
        // instead). A running app always has a window scene, so this only
        // falls back to constructing a window when one exists but has no key
        // window yet — never to the fully-anchorless case.
        guard let windowScene = UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene else {
            fatalError("No window scene available to present the Prava auth session")
        }
        return windowScene.keyWindow ?? UIWindow(windowScene: windowScene)
    }
}
