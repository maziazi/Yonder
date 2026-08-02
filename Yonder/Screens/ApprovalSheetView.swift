import SwiftUI

/// TONE: premium/refined, same register as Plan Preview — this is still the
/// commitment moment, not yet the calm of execution. INSPIRATION: Apple
/// Wallet's payment-confirmation sheet. THE ONE MEMORABLE THING: the cap
/// number is the only large element on screen — everything else is quiet
/// context around one unambiguous fact.
///
/// Note: this build has no backend yet, so approval always goes through
/// `MockPravaClient` (`ApprovalRequest.simulated`). The real integration
/// point is `WebAuthenticationSession` opening the `.web` case's URL before
/// calling `viewModel.approve` — see PravaClient.swift. Nothing here should
/// have to change when that lands; only what happens between tapping the
/// button and the result reveal does.
struct ApprovalSheetView: View {
    @Bindable var viewModel: TripViewModel
    let plan: Plan
    @Environment(\.dismiss) private var dismiss

    private enum LocalStage {
        case idle, authorizing, revealed
    }

    @State private var stage: LocalStage = .idle

    private var total: Money { plan.total(using: viewModel.catalogue) }
    private var itemNames: String {
        let titles = plan.items.compactMap { viewModel.catalogue.item(id: $0.skuID)?.title }
        guard titles.count > 1 else { return titles.first ?? "" }
        return titles.dropLast().joined(separator: ", ") + ", and " + titles[titles.count - 1]
    }

    var body: some View {
        VStack(spacing: 24) {
            Capsule()
                .fill(Color.yonderDivider)
                .frame(width: 36, height: 5)
                .padding(.top, 10)

            switch stage {
            case .idle, .authorizing:
                authorizationContent
            case .revealed:
                resultContent
            }

            Spacer()
        }
        .padding(.horizontal, 24)
        .background(Color.yonderBackground.ignoresSafeArea())
        .interactiveDismissDisabled(stage == .authorizing)
        .onChange(of: viewModel.phase) { _, newPhase in
            guard case .executing = newPhase, stage == .authorizing else { return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) {
                stage = .revealed
            }
            YonderHaptics.notification(.success)
            Task {
                try? await Task.sleep(for: .milliseconds(800))
                dismiss()
            }
        }
    }

    private var authorizationContent: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Text(total.formatted)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.yonderTextPrimary)
                Text("This is the most Yonder can spend on your behalf.")
                    .font(.subheadline)
                    .foregroundStyle(Color.yonderTextSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 12)

            Text("It will charge \(itemNames) — one at a time.")
                .font(.callout)
                .foregroundStyle(Color.yonderTextSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)

            if let error = viewModel.approvalError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(Color.yonderWarning)
                    .multilineTextAlignment(.center)
            }

            Button {
                YonderHaptics.impact(.medium)
                stage = .authorizing
                viewModel.approve(plan: plan)
            } label: {
                HStack {
                    if stage == .authorizing {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "faceid")
                    }
                    Text(stage == .authorizing ? "Waiting for Face ID…" : "Authorize with Face ID")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(YonderPrimaryButtonStyle())
            .disabled(stage == .authorizing)
            .padding(.top, 8)

            Text("One-time approval. Yonder cannot spend beyond this amount.")
                .font(.caption)
                .foregroundStyle(Color.yonderTextSecondary)
                .multilineTextAlignment(.center)
        }
    }

    private var resultContent: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 52))
                .foregroundStyle(Color.yonderSuccess)
                .symbolEffect(.bounce, value: stage == .revealed)
            Text("Approved")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.yonderTextPrimary)
        }
        .padding(.top, 40)
        .transition(.scale.combined(with: .opacity))
    }
}

#Preview {
    let vm = TripViewModel()
    return ApprovalSheetView(
        viewModel: vm,
        plan: Plan(version: 2, items: [
            PlanItem(skuID: "stay_kaliurang_homestay", day: 1, startMinutes: 14 * 60, reason: "")
        ])
    )
}
