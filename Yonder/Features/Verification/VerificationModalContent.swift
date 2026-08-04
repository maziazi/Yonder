//
//  VerificationModalContent.swift
//  Yonder — Provenance
//
//  Frame 4 + 5a/5b, merged into one modal. Previously "verifying" was a
//  NavigationStack push and the result was a separate sheet — dismissing
//  the push and immediately presenting a sheet on top of it read as two
//  disconnected screens for what's really one continuous moment: watch the
//  agent check, then see what it found. Now it's one sheet that swaps its
//  content in place the instant a report exists, instead of popping and
//  re-presenting.
//

import SwiftUI

struct VerificationModalContent: View {
    let listing: Listing
    @Environment(AppModel.self) private var model

    private var report: VerificationReport? {
        model.reportsByWatchlist[listing.watchlistID]
    }

    var body: some View {
        if let report {
            if report.passed {
                VerificationPassView(report: report)
            } else {
                VerificationBlockedView(report: report)
            }
        } else {
            VerificationProgressView(listing: listing)
        }
    }
}
