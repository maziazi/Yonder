import SwiftUI
import MapKit

/// TONE: premium/refined. INSPIRATION: Apple Journal's editorial card
/// layout. THE ONE MEMORABLE THING: the validator visibly rejecting its own
/// first draft — the total ticks down on camera and the swapped item is
/// named, not hidden behind a toast.
struct PlanPreviewView: View {
    @Bindable var viewModel: TripViewModel
    @State private var showApproval: Bool

    init(viewModel: TripViewModel, showApprovalInitially: Bool = false) {
        self.viewModel = viewModel
        self._showApproval = State(initialValue: showApprovalInitially)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                content
                Spacer(minLength: 90)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
        }
        .background(Color.yonderBackground.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) { ctaBar }
        .sheet(isPresented: $showApproval) {
            if case .previewFinal(let plan) = viewModel.phase {
                ApprovalSheetView(viewModel: viewModel, plan: plan)
            }
        }
        .navigationTitle("Your trip")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.phase {
        case .composing:
            composingState

        case .previewDraft(let plan):
            totalHeader(plan: plan)
            mapCard(plan: plan)
            itemList(plan: plan, offendingID: nil)

        case .repairing(let previous, let issues):
            totalHeader(plan: previous)
            validatorBanner(issues: issues)
            mapCard(plan: previous)
            itemList(plan: previous, offendingID: offendingSKU(in: previous))

        case .previewFinal(let plan):
            totalHeader(plan: plan)
            if let note = viewModel.adjustmentNote {
                adjustmentBanner(note: note)
            }
            mapCard(plan: plan)
            itemList(plan: plan, offendingID: nil)

        case .cannotFit(let cheapest):
            cannotFitState(cheapest: cheapest)

        case .repeatedFailure:
            repeatedFailureState

        case .intake, .executing, .finished:
            EmptyView()
        }
    }

    // MARK: - Composing (Frame 5)

    private var composingState: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Composing your plan from Yogyakarta's long-tail spots…")
                .font(.subheadline)
                .foregroundStyle(Color.yonderTextSecondary)
                .padding(.top, 4)

            ForEach(0..<3, id: \.self) { _ in skeletonCard }
        }
    }

    private var skeletonCard: some View {
        RoundedRectangle(cornerRadius: YonderRadius.card)
            .fill(Color.yonderSurface)
            .frame(height: 128)
            .overlay(
                RoundedRectangle(cornerRadius: YonderRadius.card)
                    .strokeBorder(Color.yonderDivider, lineWidth: 1)
            )
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 8) {
                    Capsule().fill(Color.yonderDivider).frame(width: 90, height: 12)
                    Capsule().fill(Color.yonderDivider).frame(width: 150, height: 16)
                    Spacer()
                    Capsule().fill(Color.yonderDivider).frame(width: 60, height: 12)
                }
                .padding(16)
            }
    }

    // MARK: - Total header

    private func totalHeader(plan: Plan) -> some View {
        let total = plan.total(using: viewModel.catalogue)
        let overCap = total > viewModel.brief.budgetCap
        return VStack(alignment: .leading, spacing: 2) {
            Text(total.formatted)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(overCap ? Color.yonderWarning : Color.yonderTextPrimary)
                .contentTransition(.numericText())
                .animation(.spring(response: 0.5, dampingFraction: 0.8), value: total)
            Text("\(viewModel.brief.budgetCap.formatted) cap")
                .font(.subheadline)
                .foregroundStyle(Color.yonderTextSecondary)
        }
        .padding(.bottom, 4)
    }

    // MARK: - Validator banner (Frame 7)

    private func validatorBanner(issues: [ValidationIssue]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.yonderWarning))
                VStack(alignment: .leading, spacing: 2) {
                    Text(issues.first?.message ?? "This plan needs adjusting.")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.yonderTextPrimary)
                    Text("Adjusting your plan…")
                        .font(.footnote)
                        .foregroundStyle(Color.yonderTextSecondary)
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: YonderRadius.card).fill(Color.yonderSurface))
        .overlay(RoundedRectangle(cornerRadius: YonderRadius.card).strokeBorder(Color.yonderWarning.opacity(0.35), lineWidth: 1))
        .transition(.opacity)
        .onAppear { YonderHaptics.impact(.medium) }
    }

    // MARK: - Adjustment note (Frame 7, persists into Frame 8)

    private func adjustmentBanner(note: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .font(.subheadline)
                .foregroundStyle(Color.yonderSuccess)
            Text(note)
                .font(.footnote)
                .foregroundStyle(Color.yonderTextSecondary)
        }
        .padding(.bottom, 4)
        .onAppear { YonderHaptics.notification(.success) }
    }

    // MARK: - Map (static — no CoreLocation, no live position)

    private func mapCard(plan: Plan) -> some View {
        let skus = plan.items.compactMap { viewModel.catalogue.item(id: $0.skuID) }
        return Group {
            if !skus.isEmpty {
                TripMapCard(items: skus)
            }
        }
    }

    // MARK: - Item list

    private func offendingSKU(in plan: Plan) -> String? {
        let anchor = "stay_kaliurang_homestay"
        return plan.items
            .filter { $0.skuID != anchor }
            .compactMap { item in viewModel.catalogue.item(id: item.skuID) }
            .max(by: { $0.price < $1.price })?
            .id
    }

    private func itemList(plan: Plan, offendingID: String?) -> some View {
        VStack(spacing: 12) {
            ForEach(plan.items.sorted(by: { $0.day == $1.day ? $0.startMinutes < $1.startMinutes : $0.day < $1.day })) { item in
                if let sku = viewModel.catalogue.item(id: item.skuID) {
                    PlanItemCard(sku: sku, item: item, isOffending: item.skuID == offendingID)
                }
            }
        }
    }

    // MARK: - Empty / failure states

    private func cannotFitState(cheapest: Money) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "wallet.pass")
                .font(.title)
                .foregroundStyle(Color.yonderTextSecondary)
            Text("Nothing fits that cap")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.yonderTextPrimary)
            Text("The cheapest trip Yonder can put together here is \(cheapest.formatted). Raise the cap to see a plan.")
                .font(.subheadline)
                .foregroundStyle(Color.yonderTextSecondary)
            Button {
                YonderHaptics.selection()
                viewModel.resetToIntake()
            } label: {
                Text("Adjust budget")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(YonderPrimaryButtonStyle())
            .padding(.top, 6)
        }
        .padding(.top, 40)
    }

    private var repeatedFailureState: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title)
                .foregroundStyle(Color.yonderWarning)
            Text("Couldn't settle on a plan")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.yonderTextPrimary)
            Text("The validator kept rejecting the planner's attempts. Rather than keep guessing, Yonder is stopping here — try a different budget or preference.")
                .font(.subheadline)
                .foregroundStyle(Color.yonderTextSecondary)
            Button {
                YonderHaptics.selection()
                viewModel.resetToIntake()
            } label: {
                Text("Start over")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(YonderPrimaryButtonStyle())
            .padding(.top, 6)
        }
        .padding(.top, 40)
        .onAppear { YonderHaptics.notification(.error) }
    }

    // MARK: - CTA

    @ViewBuilder
    private var ctaBar: some View {
        if case .previewFinal(let plan) = viewModel.phase {
            VStack(spacing: 0) {
                Divider().overlay(Color.yonderDivider)
                Button {
                    YonderHaptics.impact(.medium)
                    showApproval = true
                } label: {
                    Text("Approve — \(plan.total(using: viewModel.catalogue).formatted)")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(YonderPrimaryButtonStyle())
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
            }
            .background(.regularMaterial)
        }
    }
}

// MARK: - Item card

private struct PlanItemCard: View {
    let sku: CatalogueItem
    let item: PlanItem
    var isOffending: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(sku.kind.label, systemImage: sku.kind.symbolName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.yonderTextSecondary)
                Spacer()
                Text("Day \(item.day) · \(Validator.clock(item.startMinutes))")
                    .font(.caption)
                    .foregroundStyle(Color.yonderTextSecondary)
            }

            HStack(alignment: .firstTextBaseline) {
                Text(sku.title)
                    .font(.headline)
                    .foregroundStyle(Color.yonderTextPrimary)
                Spacer()
                Text(sku.price.formatted)
                    .font(.headline)
                    .foregroundStyle(Color.yonderTextPrimary)
            }

            Text(item.reason)
                .font(.callout)
                .fontDesign(.serif)
                .foregroundStyle(Color.yonderTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: YonderRadius.card).fill(Color.yonderSurface))
        .overlay(
            RoundedRectangle(cornerRadius: YonderRadius.card)
                .strokeBorder(isOffending ? Color.yonderWarning.opacity(0.5) : Color.yonderDivider, lineWidth: isOffending ? 1.5 : 1)
        )
        .scaleEffect(isOffending ? 1.02 : 1)
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: isOffending)
    }
}

// MARK: - Map card

/// Static — no `CoreLocation`, no live position, no interaction. Just the
/// plan's pins, so the traveller sees how the days lay out geographically
/// without Yonder asking for a location permission it has no other use for.
private struct TripMapCard: View {
    let items: [CatalogueItem]

    private var region: MKCoordinateRegion {
        let lats = items.map(\.latitude)
        let lons = items.map(\.longitude)
        let minLat = lats.min() ?? -7.7956
        let maxLat = lats.max() ?? -7.7956
        let minLon = lons.min() ?? 110.3695
        let maxLon = lons.max() ?? 110.3695
        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2,
            longitude: (minLon + maxLon) / 2
        )
        // Generous padding — five real Yogyakarta pins span a wide area,
        // and pins right at the card's edge read as clipped, not curated.
        let span = MKCoordinateSpan(
            latitudeDelta: max((maxLat - minLat) * 1.6, 0.08),
            longitudeDelta: max((maxLon - minLon) * 1.6, 0.08)
        )
        return MKCoordinateRegion(center: center, span: span)
    }

    var body: some View {
        Map(initialPosition: .region(region)) {
            ForEach(items) { item in
                Marker(item.title, systemImage: item.kind.symbolName, coordinate: item.coordinate)
                    .tint(Color.yonderTextPrimary)
            }
        }
        .mapStyle(.standard(elevation: .flat))
        .frame(height: 170)
        .clipShape(RoundedRectangle(cornerRadius: YonderRadius.card))
        .overlay(
            RoundedRectangle(cornerRadius: YonderRadius.card)
                .strokeBorder(Color.yonderDivider, lineWidth: 1)
        )
        // Static by design: a pannable map nested in a vertical ScrollView
        // fights the outer scroll gesture. This card is for orientation at a
        // glance, not for exploring — see DESIGN_PROMPT's "near-zero motion."
        .allowsHitTesting(false)
    }
}

#Preview {
    NavigationStack {
        PlanPreviewView(viewModel: {
            let vm = TripViewModel()
            vm.startPlanning()
            return vm
        }())
    }
}
