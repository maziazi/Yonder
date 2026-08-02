//
//  ListingBanner.swift
//  Yonder — Provenance
//
//  Frame 3. A floating banner above content = a control layer, which is
//  why it's the only place Liquid Glass is used in the app's content layer.
//

import SwiftUI

struct ListingBanner: View {
    let listing: Listing
    let onOpen: () -> Void
    let onDismiss: () -> Void

    @State private var hasEntered = false

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                SealMark(size: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text("New listing found")
                        .font(.subheadline.weight(.semibold))
                    Text("\(listing.cardName) — \(listing.price.usd)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text("Verifying authenticity…")
                        .font(.caption2)
                        .foregroundStyle(Brand.seal)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
        .padding(.horizontal, 12)
        .scaleEffect(hasEntered ? 1 : 0.9)
        .opacity(hasEntered ? 1 : 0)
        .offset(y: hasEntered ? 0 : -24)
        .onAppear {
            withAnimation(.bouncy(duration: 0.5, extraBounce: 0.2)) { hasEntered = true }
        }
        .gesture(
            DragGesture(minimumDistance: 12)
                .onEnded { value in
                    if value.translation.height < -20 { onDismiss() }
                }
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Open verification progress")
    }
}
