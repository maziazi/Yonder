//
//  SealMark.swift
//  Yonder — Provenance
//
//  The app's signature motif: a gold authentication seal.
//  Replaces the role STEPN's "lightning bolt" played — one symbol
//  repeated consistently, not scattered random decoration. Used in the
//  banner, empty state, the passed screen, and the receipt.
//

import SwiftUI

struct SealMark: View {
    var size: CGFloat = 96
    /// Full (gold) seal for passed; neutral outline for a passive state.
    var isAuthenticated: Bool = true

    private var notchCount: Int { 36 }

    var body: some View {
        ZStack {
            // Edge notches — the visual language of a notary/wax seal.
            ForEach(0..<notchCount, id: \.self) { index in
                Capsule()
                    .fill(isAuthenticated ? Brand.sealSolid : Color.secondary)
                    .frame(width: size * 0.028, height: size * 0.075)
                    .offset(y: -size * 0.5)
                    .rotationEffect(.degrees(Double(index) / Double(notchCount) * 360))
            }
            .opacity(isAuthenticated ? 0.9 : 0.35)

            Circle()
                .fill(isAuthenticated ? AnyShapeStyle(Brand.sealFoil)
                                      : AnyShapeStyle(Color.secondary.opacity(0.15)))
                .frame(width: size * 0.88, height: size * 0.88)

            // Inner emboss ring — gives a raised feel, not a flat sticker.
            Circle()
                .strokeBorder(
                    Color.black.opacity(isAuthenticated ? 0.22 : 0.08),
                    lineWidth: size * 0.012
                )
                .frame(width: size * 0.74, height: size * 0.74)

            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundStyle(isAuthenticated ? Color.black.opacity(0.72) : Color.secondary)
        }
        .frame(width: size, height: size)
        .compositingGroup()
        .shadow(
            color: isAuthenticated ? Brand.sealSolid.opacity(0.35) : .clear,
            radius: size * 0.18,
            y: size * 0.06
        )
        .accessibilityHidden(true)
    }
}

/// Hero version: the seal "stamps" onto the screen with expanding rings.
/// This is the app's only moment of celebration — deliberately not
/// confetti, because the product's tone around money is premium/serious.
struct SealStamp: View {
    var size: CGFloat = 128

    @State private var hasLanded = false
    @State private var ringProgress: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                let delay = CGFloat(index) * 0.18
                let progress = max(0, min(1, ringProgress - delay))
                Circle()
                    .strokeBorder(Brand.sealSolid, lineWidth: 2)
                    .frame(width: size * (1 + progress * 1.5),
                           height: size * (1 + progress * 1.5))
                    .opacity(Double(1 - progress) * 0.55)
            }

            SealMark(size: size)
                .scaleEffect(hasLanded ? 1 : 1.55)
                .opacity(hasLanded ? 1 : 0)
                .rotationEffect(.degrees(hasLanded ? 0 : -14))
        }
        .frame(height: size * 1.6)
        .onAppear(perform: land)
    }

    private func land() {
        guard !hasLanded else { return }

        if reduceMotion {
            hasLanded = true
            Haptics.success()
            return
        }

        withAnimation(.bouncy(duration: 0.55, extraBounce: 0.28)) {
            hasLanded = true
        }
        Haptics.stamp()

        withAnimation(.easeOut(duration: 1.6)) {
            ringProgress = 1.4
        }

        Task {
            try? await Task.sleep(for: .milliseconds(180))
            Haptics.success()
        }
    }
}

#Preview("Seal") {
    VStack(spacing: 40) {
        SealStamp()
        SealMark(size: 64, isAuthenticated: false)
    }
    .padding()
}
