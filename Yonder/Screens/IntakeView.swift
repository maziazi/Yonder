import SwiftUI

/// TONE: warm/organic. INSPIRATION: Apple Fitness's setup flow — one
/// question at a time, answered questions collapse into a chip, the next
/// question breathes in beneath it. THE ONE MEMORABLE THING: destinations
/// aren't a free-text field — they're a short, honest list of the only
/// places Yonder actually has a real storefront, each with one concrete
/// reason it's there rather than marketing copy.
struct IntakeView: View {
    @Bindable var viewModel: TripViewModel
    @FocusState private var budgetFieldFocused: Bool

    private enum Step: Int, CaseIterable {
        case destination, days, budget, preference
    }

    @State private var step: Step = .destination
    @State private var budgetText: String = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header

                answeredChips

                if step == .destination {
                    destinationCard
                } else if step == .days {
                    daysCard
                } else if step == .budget {
                    budgetCard
                } else if step == .preference {
                    preferenceCard
                }

                Spacer(minLength: 90)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
        .background(Color.yonderBackground.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            if step == .preference {
                ctaBar
            }
        }
        .onAppear {
            budgetText = viewModel.brief.budgetCap.apiAmount
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Plan your trip")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.yonderTextPrimary)
            Text("A few short questions, then the agent takes it from here.")
                .font(.subheadline)
                .foregroundStyle(Color.yonderTextSecondary)
        }
        .padding(.top, 8)
    }

    // MARK: - Answered chips

    @ViewBuilder
    private var answeredChips: some View {
        let answered = Step.allCases.filter { $0.rawValue < step.rawValue }
        if !answered.isEmpty {
            HStack(spacing: 8) {
                ForEach(answered, id: \.self) { answeredStep in
                    chipSummary(for: answeredStep)
                }
            }
            .transition(.opacity)
        }
    }

    private func chipSummary(for step: Step) -> some View {
        let text: String = switch step {
        case .destination: viewModel.brief.destination.city
        case .days: "\(viewModel.brief.days) day\(viewModel.brief.days == 1 ? "" : "s")"
        case .budget: viewModel.brief.budgetCap.formatted
        case .preference: viewModel.brief.preference.rawValue
        }
        return Text(text)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Color.yonderTextPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(Color.yonderSurface))
            .overlay(Capsule().strokeBorder(Color.yonderDivider, lineWidth: 1))
    }

    // MARK: - Step 1: Destination

    private var destinationCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Where to?")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.yonderTextPrimary)
            Text("Yonder only operates a real storefront in these places — not a free-text search.")
                .font(.footnote)
                .foregroundStyle(Color.yonderTextSecondary)

            VStack(spacing: 10) {
                ForEach(Catalogue.all.map(\.destination)) { destination in
                    destinationOption(destination)
                }
            }
            .padding(.top, 4)
        }
        .transition(.opacity.combined(with: .move(edge: .trailing)))
    }

    private func destinationOption(_ destination: Destination) -> some View {
        let isSelected = viewModel.brief.destination.id == destination.id
        return Button {
            YonderHaptics.selection()
            viewModel.brief.destination = destination
            withAnimation(.snappy) { step = .days }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(destination.city)
                        .font(.headline)
                    Text(destination.country)
                        .font(.caption)
                        .opacity(0.8)
                    Text(destination.tagline)
                        .font(.footnote)
                        .fontDesign(.serif)
                        .opacity(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.white)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(isSelected ? Color.white : Color.yonderTextPrimary)
            .background(
                RoundedRectangle(cornerRadius: YonderRadius.card)
                    .fill(isSelected ? Color.yonderAccent : Color.yonderSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: YonderRadius.card)
                    .strokeBorder(isSelected ? Color.clear : Color.yonderDivider, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Step 2: Days

    private var daysCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("How many days?")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.yonderTextPrimary)

            HStack(spacing: 10) {
                ForEach([1, 2], id: \.self) { count in
                    dayOption(count)
                }
            }
        }
        .transition(.opacity.combined(with: .move(edge: .trailing)))
    }

    private func dayOption(_ count: Int) -> some View {
        let isSelected = viewModel.brief.days == count
        return Button {
            YonderHaptics.selection()
            viewModel.brief.days = count
            withAnimation(.snappy) { step = .budget }
        } label: {
            VStack(spacing: 4) {
                Text("\(count)")
                    .font(.system(.title, design: .rounded, weight: .bold))
                Text(count == 1 ? "day" : "days")
                    .font(.subheadline)
            }
            .frame(maxWidth: .infinity, minHeight: 76)
            .foregroundStyle(isSelected ? Color.white : Color.yonderTextPrimary)
            .background(
                RoundedRectangle(cornerRadius: YonderRadius.control)
                    .fill(isSelected ? Color.yonderAccent : Color.yonderSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: YonderRadius.control)
                    .strokeBorder(isSelected ? Color.clear : Color.yonderDivider, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Step 3: Budget

    private var budgetCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("What's your spending cap?")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.yonderTextPrimary)

            HStack(spacing: 8) {
                Text("$")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.yonderAccent)
                TextField("0", text: $budgetText)
                    .keyboardType(.decimalPad)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.yonderTextPrimary)
                    .focused($budgetFieldFocused)
                    .onChange(of: budgetText) { _, newValue in
                        applyBudget(newValue)
                    }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: YonderRadius.card).fill(Color.yonderSurface))

            Text(budgetHint)
                .font(.footnote)
                .foregroundStyle(Color.yonderTextSecondary)

            Button {
                YonderHaptics.selection()
                budgetFieldFocused = false
                withAnimation(.snappy) { step = .preference }
            } label: {
                Text("Continue")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(YonderPrimaryButtonStyle())
            .disabled(viewModel.brief.budgetCap <= .zero)
        }
        .transition(.opacity.combined(with: .move(edge: .trailing)))
    }

    /// Priced from the *selected* destination's real catalogue, not a
    /// hardcoded Yogyakarta figure — each city has a slightly different
    /// price band (see Catalogue.swift).
    private var budgetHint: String {
        let prices = viewModel.catalogue.items.map(\.price).sorted()
        guard let cheapest = prices.first, let priciest = prices.last else {
            return "A 2–3 item plan will fit comfortably here."
        }
        let realisticLow = prices.prefix(2).reduce(Money.zero, +)
        let realisticHigh = prices.suffix(3).reduce(Money.zero, +)
        return "Bookings here run \(cheapest.formatted)–\(priciest.formatted). A 2–3 item plan lands around \(realisticLow.formatted)–\(realisticHigh.formatted)."
    }

    private func applyBudget(_ raw: String) {
        // The decimal-pad keyboard shows "," as the decimal key on
        // non-US locales; normalise it so input works everywhere while
        // display stays pinned to "$X.XX" (see Money.formatted).
        let normalised = raw.replacingOccurrences(of: ",", with: ".")
        let digitsAndDot = normalised.filter { $0.isNumber || $0 == "." }
        guard let value = Decimal(string: digitsAndDot, locale: Locale(identifier: "en_US")), value >= 0 else { return }
        let cents = (value * 100).roundedToInt()
        viewModel.brief.budgetCap = Money(minorUnits: cents)
    }

    // MARK: - Step 4: Preference

    private var preferenceCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("What matters most to you?")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.yonderTextPrimary)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(TripBrief.Preference.allCases) { preference in
                    preferenceChip(preference)
                }
            }
        }
        .transition(.opacity.combined(with: .move(edge: .trailing)))
    }

    private func preferenceChip(_ preference: TripBrief.Preference) -> some View {
        let isSelected = viewModel.brief.preference == preference
        return Button {
            YonderHaptics.selection()
            viewModel.brief.preference = preference
        } label: {
            VStack(spacing: 8) {
                Image(systemName: preference.symbolName)
                    .font(.title2)
                Text(preference.rawValue)
                    .font(.subheadline.weight(.medium))
            }
            .frame(maxWidth: .infinity, minHeight: 84)
            .foregroundStyle(isSelected ? Color.white : Color.yonderTextPrimary)
            .background(
                RoundedRectangle(cornerRadius: YonderRadius.control)
                    .fill(isSelected ? Color.yonderAccent : Color.yonderSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: YonderRadius.control)
                    .strokeBorder(isSelected ? Color.clear : Color.yonderDivider, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - CTA

    private var ctaBar: some View {
        VStack(spacing: 0) {
            Divider().overlay(Color.yonderDivider)
            Button {
                YonderHaptics.impact(.medium)
                viewModel.startPlanning()
            } label: {
                Text("Plan my trip")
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

private extension Decimal {
    func roundedToInt() -> Int {
        var value = self
        var result = Decimal()
        NSDecimalRound(&result, &value, 0, .plain)
        return (result as NSDecimalNumber).intValue
    }
}

struct YonderPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: YonderRadius.control)
                    .fill(Color.yonderAccent)
                    .opacity(configuration.isPressed ? 0.85 : 1)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

#Preview {
    IntakeView(viewModel: TripViewModel())
}
