//
//  ProvenanceAgent.swift
//  Yonder — Provenance
//
//  Client-side agent simulation. Every function here is a seam for the
//  real backend: once the endpoint exists, replace the method body with
//  a network call — the signature is already async and shouldn't need to
//  change.
//
//  Seams still waiting on the backend:
//    - pollForListing(...)   -> GET  /watchlists/:id/listings
//    - runVerification(...)  -> POST /verify        (FR-3 to FR-7)
//
//  Checkout (Frame 7-9) is no longer simulated here — AppModel talks to the
//  real backend via BackendClient, which makes real Prava sandbox calls.
//  See PravaApprovalView, PravaAuthSession, AppModel.runCheckout.
//
//  Steps 1 & 2 stay deterministic by design (the demo needs a repeatable
//  pass/fail branch — see SDD §5). Steps 3 & 4 below are NOT hardcoded:
//  step 3 sends the actual listing photo to the backend's GPT-4o vision
//  endpoint (`/api/cards/inspect`) and uses the model's own verdict; step 4
//  scans the actual listing text for red-flag phrases. Both can genuinely
//  fail on real input, they're just fed clean input in the current demo
//  scenarios.
//

import Foundation
import UIKit

@MainActor
final class ProvenanceAgent {

    /// Pause between steps. Long enough for a judge to read, short enough
    /// that the demo doesn't feel like it's hanging.
    private let stepDuration: Duration = .milliseconds(900)

    // MARK: - Frame 2 -> 3: listing discovery

    /// Builds a listing that matches the watchlist, complete with real card
    /// art from the Pokémon TCG API. Certificate number & price stay
    /// deterministic per scenario so the demo is repeatable — only the
    /// photo and set metadata come from the network.
    ///
    /// If the API fails/times out, `art` is nil and `SlabArtwork` falls
    /// back to its placeholder view — not a reason to stop the flow.
    func buildListing(for watchlist: Watchlist) async -> Listing {
        // Exact set name, not the loose "Base" — "Base" as a substring hint
        // also matched "Expedition Base Set", feeding the wrong photo into
        // step 3's vision check and causing a real (if accidental) failure.
        let art = await PokemonTCGService.shared.search(
            cardName: Self.baseName(from: watchlist.cardName),
            setHint: "Base Set"
        )

        switch watchlist.scenario {
        case .authentic:
            return Listing(
                id: UUID(),
                watchlistID: watchlist.id,
                cardName: watchlist.cardName,
                certificateNumber: "68412055",
                grade: watchlist.minimumGrade.rawValue,
                price: 320,
                merchant: watchlist.merchant,
                sellerHandle: "@vintage_collector",
                foundAt: .now,
                scenario: .authentic,
                sellerNote: "Pulled from a personal collection, stored in a binder sleeve since 2019. Certificate and grade shown match the listing photo exactly. Happy to answer questions before purchase.",
                art: art
            )
        case .forgedCertificate:
            return Listing(
                id: UUID(),
                watchlistID: watchlist.id,
                cardName: watchlist.cardName,
                certificateNumber: "91330784",
                grade: watchlist.minimumGrade.rawValue,
                price: 190,
                merchant: watchlist.merchant,
                sellerHandle: "@fastdeal_store",
                foundAt: .now,
                scenario: .forgedCertificate,
                sellerNote: "Urgent sale, no returns, cash only. Sold as-is, grading may not be 100% accurate — final sale, no refunds.",
                art: art
            )
        }
    }

    /// Watchlist name ("Charizard Base Set 1999") -> plain card name for
    /// the API query ("Charizard"). The API matches better on the species
    /// name alone; "Base"/"Set"/year just gets in the way of the search.
    private static func baseName(from watchlistName: String) -> String {
        watchlistName
            .components(separatedBy: .whitespaces)
            .first ?? watchlistName
    }

    // MARK: - Frame 4: verification pipeline

    /// Runs 4 steps in sequence, emitting state on every change.
    /// Fail-fast: once one step fails, the rest are NOT run (SDD §5).
    func runVerification(
        on listing: Listing,
        onUpdate: @escaping ([VerificationStep]) -> Void
    ) async -> VerificationReport {

        var steps = VerificationStep.pipeline
        onUpdate(steps)

        for index in steps.indices {
            steps[index].state = .running
            onUpdate(steps)

            try? await Task.sleep(for: stepDuration)

            let outcome = await evaluate(step: steps[index], for: listing)
            steps[index].state = outcome.passed ? .passed : .failed
            steps[index].evidence = outcome.evidence
            onUpdate(steps)

            guard outcome.passed else {
                // Fail-fast — remaining steps are left .pending as proof
                // the pipeline truly stopped, rather than silently continuing.
                return VerificationReport(
                    id: UUID(),
                    listing: listing,
                    steps: steps,
                    passed: false,
                    completedAt: .now
                )
            }
        }

        return VerificationReport(
            id: UUID(),
            listing: listing,
            steps: steps,
            passed: true,
            completedAt: .now
        )
    }

    private func evaluate(
        step: VerificationStep,
        for listing: Listing
    ) async -> (passed: Bool, evidence: String) {
        switch step.id {
        case 1:
            if let art = listing.art {
                return (true, "Read: #\(listing.certificateNumber) · \(art.setName) #\(art.cardNumber)")
            }
            return (true, "Read: #\(listing.certificateNumber)")

        case 2:
            // The one deliberately-scripted failure point in the demo —
            // the product's core differentiator.
            if listing.scenario == .forgedCertificate {
                return (false, "Certificate #\(listing.certificateNumber) was not found in the official PSA database.")
            }
            if let art = listing.art {
                return (true, "Match — \(art.name), \(art.setName), PSA \(listing.grade)")
            }
            return (true, "Match — \(listing.cardName), PSA \(listing.grade)")

        case 3:
            return await inspectPhotoWithVision(for: listing)

        case 4:
            return Self.scanForRedFlags(in: listing.sellerNote)

        default:
            return (true, "OK")
        }
    }

    /// Sends the actual listing photo to the backend's GPT-4o vision endpoint
    /// and uses the model's own authentic/inauthentic verdict — real bytes,
    /// real model call, real reasoning in the evidence text.
    ///
    /// A missing reference photo is a pre-existing data gap, not a new
    /// failure mode — stays a pass, same as before. A failed *vision* call
    /// (timeout, OpenAI outage, malformed response) is new: per the
    /// no-fake-success rule this whole app follows, that must show up as a
    /// real step failure, not a silent pass just because infra hiccuped.
    private func inspectPhotoWithVision(for listing: Listing) async -> (passed: Bool, evidence: String) {
        guard let art = listing.art else {
            return (true, "No reference photo on file — skipped, not treated as a fraud signal")
        }

        do {
            let result = try await BackendClient.shared.inspectPhoto(
                imageUrl: art.imageURLLarge.absoluteString,
                cardName: listing.cardName,
                setName: art.setName
            )
            return (
                result.authentic,
                "\(result.reasoning) (confidence: \(result.confidence))"
            )
        } catch {
            return (
                false,
                "Vision check unavailable (\(error.localizedDescription)) — treated as unverified, not authentic"
            )
        }
    }

    /// Real keyword scan over the actual listing text — deterministic
    /// string matching, not an LLM, but genuinely computed against
    /// whatever the seller actually wrote (see `buildListing`).
    private static let redFlagPhrases = [
        "no returns", "no refunds", "final sale", "as-is", "as is",
        "cash only", "urgent sale", "not 100%", "not guaranteed",
        "may not be accurate", "sold as seen"
    ]

    private static func scanForRedFlags(in sellerNote: String) -> (passed: Bool, evidence: String) {
        let normalized = sellerNote.lowercased()
        let hits = redFlagPhrases.filter { normalized.contains($0) }

        if hits.isEmpty {
            return (true, "Clean — 0 risky phrases in seller notes")
        }
        return (
            false,
            "Found \(hits.count) risky phrase\(hits.count == 1 ? "" : "s") in seller notes: \"\(hits.joined(separator: "\", \""))\""
        )
    }

    /// Synchronous-looking wrapper used to jump straight to a frame while
    /// rehearsing the demo / taking screenshots. Still runs the real
    /// step 3/4 checks — just without the per-step delay.
    func instantReport(for listing: Listing) async -> VerificationReport {
        var steps = VerificationStep.pipeline
        for index in steps.indices {
            let outcome = await evaluate(step: steps[index], for: listing)
            steps[index].state = outcome.passed ? .passed : .failed
            steps[index].evidence = outcome.evidence
            if !outcome.passed {
                return VerificationReport(
                    id: UUID(), listing: listing, steps: steps,
                    passed: false, completedAt: .now
                )
            }
        }
        return VerificationReport(
            id: UUID(), listing: listing, steps: steps,
            passed: true, completedAt: .now
        )
    }
}
