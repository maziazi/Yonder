//
//  DemoRouter.swift
//  Yonder — Provenance
//
//  DEBUG builds only. Jumps straight to one frame via a launch argument,
//  so rehearsing a pitch doesn't require waiting through the full flow:
//
//      xcrun simctl launch <sim> com.maziazi.Yonder -demoFrame pass
//
//  Values: verifying · pass · blocked · mandate · approval
//
//  "approval" jumps straight past the "Approve via Face ID" tap into
//  PravaApprovalView, which immediately calls the real backend and
//  presents Prava's real hosted approval page — used to confirm the live
//  sandbox screen renders correctly without driving the UI by hand first.
//
//  There is deliberately no "processing" or "receipt" shortcut. Both now
//  depend on a real backend checkout session created during a completed
//  Prava approval (see AppModel.runCheckout) — there is no honest way to
//  fake-jump to them without showing a receipt that never actually cleared
//  Prava. To reach those frames, use "approval" and complete the real
//  sandbox approval by hand; the app will carry you through processing and
//  the receipt for real.
//

#if DEBUG
import Foundation

extension AppModel {

    static var launchDemoFrame: String? {
        guard let index = CommandLine.arguments.firstIndex(of: "-demoFrame"),
              CommandLine.arguments.indices.contains(index + 1)
        else { return nil }
        return CommandLine.arguments[index + 1]
    }

    func primeDemoFrame(_ frame: String) async {
        let agent = ProvenanceAgent()

        // Screenshot-only: populates a report for every seeded watchlist
        // (both the passed and blocked scenario) and lands on the bare
        // Dashboard root — no push, no sheet — so the "currently monitoring"
        // disclosure and "watchlist history" rows can both be inspected at
        // once. Not part of the real pitch-rehearsal shortcut set above.
        // Screenshot-only, same spirit as "dashboard" above: seeds both
        // scenarios' reports so the audit log has more than one row, then
        // lands on the History tab. Not part of the real pitch-rehearsal set.
        if frame == "history" {
            for index in watchlists.indices {
                let watchlist = watchlists[index]
                let listing = await agent.buildListing(for: watchlist)
                if let art = listing.art { artByWatchlist[watchlist.id] = art }
                let report = await agent.instantReport(for: listing)
                reportsByWatchlist[watchlist.id] = report
                watchlists[index].status = report.passed ? .awaitingReview : .blocked
            }
            selectedTab = .history
            return
        }

        if frame == "dashboard" {
            // Seed data only has 2 watchlists (one per scenario) — add a
            // third, report-less, non-Base-Set, multi-word-name one here
            // (regression check for the art-lookup fix: forced "Base" hint
            // + first-word-only extraction used to fail exactly this shape
            // of name) so "currently monitoring" has something to show
            // alongside both history outcomes, without touching real seed data.
            let testWatchlist = Watchlist(cardName: "Mega Darkrai ex Pitch Black", minimumGrade: .nine, maximumPrice: 500)
            watchlists.append(testWatchlist)
            if let art = await agent.buildListing(for: testWatchlist).art {
                artByWatchlist[testWatchlist.id] = art
            }

            for index in watchlists.indices where watchlists[index].id != testWatchlist.id {
                let watchlist = watchlists[index]
                let listing = await agent.buildListing(for: watchlist)
                if let art = listing.art { artByWatchlist[watchlist.id] = art }
                let report = await agent.instantReport(for: listing)
                reportsByWatchlist[watchlist.id] = report
                watchlists[index].status = report.passed ? .awaitingReview : .blocked
            }
            selectedTab = .watch
            return
        }

        let usesForged = (frame == "blocked")
        guard let watchlist = watchlists.first(where: {
            $0.scenario == (usesForged ? .forgedCertificate : .authentic)
        }) else { return }

        let listing = await agent.buildListing(for: watchlist)
        if let art = listing.art {
            artByWatchlist[watchlist.id] = art
        }
        let report = await agent.instantReport(for: listing)
        selectedTab = .watch

        switch frame {
        case "verifying":
            verificationSteps = VerificationStep.pipeline
            verificationSteps[0].state = .passed
            verificationSteps[0].evidence = "Read: #\(listing.certificateNumber)"
            verificationSteps[1].state = .running
            verifyingListing = listing

        case "pass", "blocked":
            reportsByWatchlist[listing.watchlistID] = report
            verifyingListing = listing

        case "mandate":
            path = [.mandate(report)]

        case "approval":
            path = [.mandate(report)]
            // Let the NavigationStack push settle before presenting the
            // fullScreenCover — presenting it in the same tick races the
            // push transition and the system silently cancels the auth
            // session. A real tap on "Approve" never hits this, since the
            // mandate screen is already fully on-screen by then.
            try? await Task.sleep(for: .milliseconds(400))
            isPresentingApproval = true

        default:
            break
        }
    }
}
#endif
