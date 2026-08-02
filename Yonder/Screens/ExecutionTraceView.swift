import SwiftUI

/// TONE: calm/serene. INSPIRATION: Apple Fitness's "workout in progress"
/// screen — one big honest number up top, a steady list underneath.
/// THE ONE MEMORABLE THING: the remaining-cap number actually ticking down
/// in front of you, and then, once, refusing to move.
struct ExecutionTraceView: View {
    @Bindable var viewModel: TripViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                capHeader
                if viewModel.phase == .finished {
                    summaryCard
                }
                purchaseList
                traceLog
                Spacer(minLength: 40)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
        }
        .background(Color.yonderBackground.ignoresSafeArea())
        .navigationTitle("Execution")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
    }

    // MARK: - Cap header (Frame 12–14)

    private var capHeader: some View {
        let cap = viewModel.mandate?.cap ?? .zero
        let remaining = viewModel.mandate?.remaining ?? cap
        let fraction = cap > .zero ? Double(remaining.minorUnits) / Double(cap.minorUnits) : 0

        return VStack(alignment: .leading, spacing: 12) {
            Text("Cap remaining")
                .font(.subheadline)
                .foregroundStyle(Color.yonderTextSecondary)
            Text(remaining.formatted)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(Color.yonderTextPrimary)
                .contentTransition(.numericText())
                .animation(.spring(response: 0.6, dampingFraction: 0.8), value: remaining)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.yonderDivider)
                    Capsule()
                        .fill(Color.yonderAccent)
                        .frame(width: geo.size.width * max(0, min(1, fraction)))
                        .animation(.spring(response: 0.6, dampingFraction: 0.8), value: fraction)
                }
            }
            .frame(height: 10)
        }
    }

    // MARK: - Summary (Frame 16)

    private var summaryCard: some View {
        let charged = viewModel.purchases.filter { if case .charged = $0.status { true } else { false } }
        let spent = charged.reduce(Money.zero) { $0 + $1.amount }
        return VStack(alignment: .leading, spacing: 8) {
            Label("Trip secured", systemImage: "flag.checkered")
                .font(.headline)
                .foregroundStyle(Color.yonderTextPrimary)
            Text("\(charged.count) of \(viewModel.purchases.filter { !$0.isSimulated }.count) items purchased · \(spent.formatted) spent")
                .font(.subheadline)
                .foregroundStyle(Color.yonderTextSecondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: YonderRadius.card).fill(Color.yonderSurface))
        .transition(.opacity)
    }

    // MARK: - Purchase rows (Frame 13–15, update in place)

    private var purchaseList: some View {
        VStack(spacing: 10) {
            ForEach(viewModel.purchases) { purchase in
                PurchaseRow(purchase: purchase)
            }
        }
    }

    // MARK: - Trace log (Frame 16: "proof reel")

    private var traceLog: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Trace")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.yonderTextSecondary)
                .padding(.top, 8)

            VStack(spacing: 0) {
                ForEach(Array(viewModel.trace.enumerated()), id: \.element.id) { index, event in
                    TraceRow(event: event)
                    if index < viewModel.trace.count - 1 {
                        Divider().overlay(Color.yonderDivider).padding(.leading, 40)
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: YonderRadius.card).fill(Color.yonderSurface))
        }
    }
}

// MARK: - Purchase row

private struct PurchaseRow: View {
    let purchase: PurchaseRecord

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            statusIcon
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 3) {
                Text(purchase.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.yonderTextPrimary)
                Text(detailText)
                    .font(.caption)
                    .foregroundStyle(detailColor)

                if purchase.isSimulated {
                    Text("Simulated for demo")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Color.yonderTextSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.yonderDivider))
                }

                if case .refused = purchase.status, purchase.isSimulated {
                    Text("Yonder stopped here and did not attempt further charges.")
                        .font(.caption)
                        .foregroundStyle(Color.yonderTextSecondary)
                        .padding(.top, 2)
                }
            }
            Spacer()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: YonderRadius.card).fill(Color.yonderSurface))
        .onChange(of: purchase.status) { _, newStatus in
            switch newStatus {
            case .charged: YonderHaptics.impact(.light)
            case .refused: YonderHaptics.notification(.warning)
            case .failed: YonderHaptics.notification(.error)
            case .pending: break
            }
        }
    }

    private var detailText: String {
        switch purchase.status {
        case .pending:
            return "Charging \(purchase.amount.formatted)…"
        case .charged:
            return "\(purchase.amount.formatted) · one-time · merchant-scoped"
        case .refused(let reason):
            return "⚠ Refused · \(reason)"
        case .failed(let reason):
            return "Failed · \(reason)"
        }
    }

    private var detailColor: Color {
        switch purchase.status {
        case .refused, .failed: Color.yonderWarning
        default: Color.yonderTextSecondary
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch purchase.status {
        case .pending:
            ProgressView().controlSize(.small)
        case .charged:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.yonderSuccess)
        case .refused:
            Image(systemName: "hand.raised.fill").foregroundStyle(Color.yonderWarning)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.yonderWarning)
        }
    }
}

// MARK: - Trace row

private struct TraceRow: View {
    let event: TraceEvent

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: event.kind.symbolName)
                .font(.footnote)
                .foregroundStyle(Color.yonderTextSecondary)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(event.summary)
                    .font(.footnote)
                    .foregroundStyle(Color.yonderTextPrimary)
                if let detail = event.detail {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(Color.yonderTextSecondary)
                }
            }
            Spacer()
            if event.isSimulated {
                Text("sim")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Color.yonderTextSecondary)
            }
        }
        .padding(12)
    }
}

#Preview {
    NavigationStack {
        ExecutionTraceView(viewModel: TripViewModel())
    }
}
