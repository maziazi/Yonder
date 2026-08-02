//
//  SlabArtwork.swift
//  Yonder — Provenance
//
//  Visual representation of a graded card in its acrylic case ("slab").
//  Card photo is fetched live from the Pokémon TCG API (see
//  PokemonTCGService) — the main reason the verification screen feels
//  like a real collectible card, not a generic icon. If the search fails
//  or the device is offline, the window falls back to an abstract foil
//  texture so the slab is never shown empty.
//

import SwiftUI

struct SlabArtwork: View {
    let certificateNumber: String
    let grade: Int
    let cardName: String
    /// Real photo URL from the Pokémon TCG API. `nil` -> show the foil fallback.
    var imageURL: URL?

    /// Highlights the label strip — used in the verification report to
    /// point at exactly where the certificate number was read.
    var highlightsLabel: Bool = false

    @State private var sheen: CGFloat = -1

    var body: some View {
        VStack(spacing: 0) {
            labelStrip
            cardWindow
        }
        .background(Color(red: 0.10, green: 0.095, blue: 0.09))
        .clipShape(RoundedRectangle(cornerRadius: Brand.slabRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Brand.slabRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        }
        .overlay(alignment: .top) {
            if highlightsLabel {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Brand.seal, lineWidth: 2)
                    .frame(height: 62)
                    .padding(.horizontal, 8)
                    .padding(.top, 8)
                    .transition(.scale(scale: 1.1).combined(with: .opacity))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(cardName), PSA \(grade), certificate number \(certificateNumber)")
    }

    private var labelStrip: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("PROFESSIONAL GRADING")
                    .font(.system(size: 8, weight: .heavy))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)
                Text(cardName)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("CERT #\(certificateNumber)")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            VStack(spacing: -2) {
                Text("PSA")
                    .font(.system(size: 9, weight: .heavy))
                    .tracking(0.8)
                Text("\(grade)")
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .contentTransition(.numericText())
            }
            .foregroundStyle(Brand.seal)
        }
        .padding(.horizontal, 14)
        .frame(height: 62)
        .background(Color(red: 0.13, green: 0.125, blue: 0.115))
    }

    // MARK: - Slab window

    @ViewBuilder
    private var cardWindow: some View {
        if let imageURL {
            AsyncImage(url: imageURL, transaction: Transaction(animation: .smooth(duration: 0.4))) { phase in
                switch phase {
                case .empty:
                    loadingSkeleton
                case .success(let image):
                    realCard(image)
                case .failure:
                    fallbackFoil
                @unknown default:
                    fallbackFoil
                }
            }
            .frame(height: 220)
        } else {
            fallbackFoil
                .frame(height: 220)
        }
    }

    private func realCard(_ image: Image) -> some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.05)

            image
                .resizable()
                .aspectRatio(2.5 / 3.5, contentMode: .fit)
                .padding(.vertical, 10)

            // Acrylic sheen over the photo — a signal "this is behind slab
            // plastic," not a flat image pasted on.
            GeometryReader { geo in
                LinearGradient(
                    colors: [.clear, .white.opacity(0.14), .clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(width: geo.size.width * 0.5)
                .rotationEffect(.degrees(18))
                .offset(x: sheen * geo.size.width * 1.4)
            }
            .allowsHitTesting(false)
        }
        .onAppear(perform: startSheen)
        .transition(.opacity)
    }

    private var loadingSkeleton: some View {
        ZStack {
            Color(red: 0.13, green: 0.16, blue: 0.22)
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(0.06))
                .aspectRatio(2.5 / 3.5, contentMode: .fit)
                .padding(.vertical, 14)
                .overlay {
                    ProgressView()
                        .tint(Brand.seal)
                }
        }
    }

    /// Used if the API fails / device is offline — abstract foil, not a blank screen.
    private var fallbackFoil: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.13, green: 0.16, blue: 0.22),
                    Color(red: 0.07, green: 0.09, blue: 0.13)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            GeometryReader { geo in
                let side = min(geo.size.width, geo.size.height)
                ZStack {
                    ForEach(0..<4, id: \.self) { ring in
                        Circle()
                            .strokeBorder(Brand.sealSolid.opacity(0.10 + Double(ring) * 0.04),
                                          lineWidth: 1.5)
                            .frame(width: side * (0.32 + CGFloat(ring) * 0.16))
                    }
                    Image(systemName: "photo.badge.exclamationmark")
                        .font(.system(size: side * 0.16, weight: .medium))
                        .foregroundStyle(Brand.sealFoil)
                        .opacity(0.85)
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }

            VStack {
                Spacer()
                Text("Photo unavailable — check your connection")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.bottom, 10)
            }
        }
        .onAppear(perform: startSheen)
    }

    private func startSheen() {
        guard sheen < 0 else { return }
        withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: false)) {
            sheen = 1.6
        }
    }
}

#Preview {
    SlabArtwork(
        certificateNumber: "68412055",
        grade: 9,
        cardName: "Charizard Base Set 1999",
        imageURL: URL(string: "https://images.pokemontcg.io/base1/4_hires.png"),
        highlightsLabel: true
    )
    .padding()
}
