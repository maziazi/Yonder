//
//  PravaApprovalView.swift
//  Yonder — Provenance
//
//  Frame 7. Real Prava hosted approval — not a mock. We create a real
//  checkout session on our backend (which calls Prava's sandbox for real),
//  then hand the real iframe_url Prava returns to an ASWebAuthenticationSession.
//  Card entry and passkey/Face ID happen on Prava's own page — genuine
//  WebAuthn. Prava's page itself refuses the passkey step inside a plain
//  WKWebView (no platform authenticator access there), so this uses Apple's
//  sanctioned in-app-sheet class for auth/payment hand-offs instead — same
//  "never leaves the app" feel, but the session, not us, owns the callback
//  interception.
//

import SwiftUI

struct PravaApprovalView: View {
    let report: VerificationReport

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var phase: Phase = .creatingSession
    @State private var session: CheckoutSessionResponse?
    @State private var errorMessage: String?
    @State private var authSession = PravaAuthSession()

    private enum Phase {
        case creatingSession
        case awaitingApproval
        case completingHandoff
        case failed
    }

    var body: some View {
        statusBody
            .interactiveDismissDisabled(phase == .awaitingApproval || phase == .completingHandoff)
            .task { await createSession() }
    }

    // MARK: - Non-webview states

    @ViewBuilder
    private var statusBody: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 0)

            switch phase {
            case .creatingSession:
                ProgressView()
                    .controlSize(.large)
                Text("Opening Prava payment session…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

            case .failed:
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.orange)
                Text("Couldn't open Prava approval")
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }

            case .awaitingApproval, .completingHandoff:
                EmptyView()
            }

            Spacer(minLength: 0)

            VStack(spacing: 12) {
                if phase == .failed {
                    Button {
                        Task { await createSession() }
                    } label: {
                        Text("Try Again")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .tint(Brand.seal)
                }

                Button("Cancel", role: .cancel) {
                    Haptics.selection()
                    model.isPresentingApproval = false
                    dismiss()
                }
                .controlSize(.large)
            }
            .padding(.horizontal, Brand.gutter)
            .padding(.bottom, 12)
        }
    }

    // MARK: - Flow

    private func createSession() async {
        phase = .creatingSession
        errorMessage = nil
        do {
            let listing = report.listing
            let created = try await BackendClient.shared.createCheckoutSession(
                itemName: listing.cardName,
                amount: "\(listing.price).00",
                currency: "USD",
                merchantName: listing.merchant,
                sellerHandle: listing.sellerHandle,
                cardId: model.selectedPaymentMethodID,
                address: model.selectedAddress
            )
            session = created
            phase = .awaitingApproval
            presentApproval(for: created)
        } catch {
            fail(message: error.localizedDescription)
        }
    }

    /// Hands the real iframe_url to the system auth sheet. Its callback
    /// scheme is intentionally unreachable (see PravaAuthSession), so this
    /// only tells us the sheet closed — not whether the user actually
    /// finished. The user closes it manually once done on Prava's page;
    /// `handleSheetClosed` then asks the backend what really happened.
    private func presentApproval(for session: CheckoutSessionResponse) {
        guard let iframeUrl = URL(string: session.iframeUrl) else {
            fail(message: "Prava returned an invalid session URL")
            return
        }

        authSession.start(url: iframeUrl, onFinished: handleSheetClosed)
    }

    private func handleSheetClosed() {
        guard let session else { return }
        phase = .completingHandoff
        Task {
            do {
                try await BackendClient.shared.completeCheckoutSession(id: session.id)
                Haptics.success()
                model.approvalSucceeded(for: report, sessionID: session.id)
                dismiss()
            } catch {
                // Real outcome: Prava never issued a credential (session.js
                // never actually finished approving), or the merchant/report
                // step failed for real. Either way, this is a genuine
                // failure to show, not something to paper over.
                fail(message: error.localizedDescription)
            }
        }
    }

    private func fail(message: String) {
        errorMessage = message
        phase = .failed
        session = nil
        Haptics.guardrailStop()
    }
}
