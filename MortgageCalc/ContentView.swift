//
//  ContentView.swift
//  MortgageCalc
//
//  Main screen: hero payment card, slider inputs, and tabbed results.
//

import SwiftUI

struct ContentView: View {
    @State private var inputs = MortgageInputs()
    @State private var affordInputs = AffordabilityInputs()
    @State private var mode: AppMode = .payment
    @State private var section: ResultSection = .breakdown
    @State private var zipText = ""
    @State private var zipMessage: ZipMessage?
    @State private var marketRate: MarketRate?
    @State private var isFetchingRate = false
    @State private var rateError: String?
    @FocusState private var zipFocused: Bool

    private struct ZipMessage: Equatable {
        enum Kind { case found, notFound, failed }
        let kind: Kind
        let text: String
    }

    enum ResultSection: String, CaseIterable, Identifiable {
        case breakdown = "Breakdown"
        case trend = "Balance"
        case compare = "Compare"
        case schedule = "Schedule"
        var id: String { rawValue }
    }

    enum AppMode: String, CaseIterable, Identifiable {
        case payment = "Payment"
        case affordability = "Affordability"
        var id: String { rawValue }
    }

    private var result: MortgageResult {
        MortgageEngine.calculate(inputs: inputs)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                ambientGlow

                ScrollView {
                    VStack(spacing: 16) {
                        modePicker

                        switch mode {
                        case .payment:
                            HeroCard(inputs: inputs, result: result)
                            inputsCard
                            sectionPicker
                            sectionContent
                                .padding(.bottom, 24)
                        case .affordability:
                            AffordabilityView(loan: $inputs, inputs: $affordInputs, onApply: applyAffordability)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
                .scrollIndicators(.hidden)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("PayMyMortgage")
                        .font(.headline)
                        .foregroundStyle(.white)
                }
            }
        }
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
    }

    // Soft colored glows behind the content for depth.
    private var ambientGlow: some View {
        ZStack {
            Circle()
                .fill(Theme.accent.opacity(0.14))
                .frame(width: 340)
                .blur(radius: 90)
                .offset(x: -120, y: -320)
            Circle()
                .fill(Theme.accentSecondary.opacity(0.10))
                .frame(width: 300)
                .blur(radius: 90)
                .offset(x: 140, y: -140)
        }
        .allowsHitTesting(false)
    }

    private var sectionPicker: some View {
        Picker("Section", selection: $section) {
            ForEach(ResultSection.allCases) { item in
                Text(item.rawValue).tag(item)
            }
        }
        .pickerStyle(.segmented)
    }

    private var modePicker: some View {
        Picker("Mode", selection: $mode) {
            ForEach(AppMode.allCases) { item in
                Text(item.rawValue).tag(item)
            }
        }
        .pickerStyle(.segmented)
    }

    // Applies the affordable price to the payment calculator and flips back.
    private func applyAffordability() {
        let affordability = AffordabilityEngine.calculate(affordability: affordInputs, loan: inputs)
        let price = min(2_500_000, (affordability.maxHomePrice / 5_000).rounded() * 5_000)
        let downPercent = price > 0 ? min(affordInputs.downPaymentSaved, price) / price * 100 : 0
        withAnimation(.snappy) {
            inputs.homePrice = price
            inputs.downPaymentPercent = min(50, (downPercent / 0.5).rounded() * 0.5)
            mode = .payment
        }
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch section {
        case .breakdown:
            BreakdownView(inputs: inputs, result: result)
        case .trend:
            BalanceChartView(inputs: inputs, result: result)
            PrincipalInterestChartView(result: result)
        case .compare:
            TermComparisonView(inputs: $inputs)
        case .schedule:
            ScheduleView(result: result)
        }
    }

    private var inputsCard: some View {
        Card {
            CardTitle(title: "Loan Details", systemImage: "slider.horizontal.3")

            SliderRow(
                title: "Home Price",
                symbol: "house.fill",
                value: $inputs.homePrice,
                range: 50_000...2_500_000,
                step: 5_000,
                displayValue: inputs.homePrice.asWholeCurrency
            )

            SliderRow(
                title: "Down Payment",
                symbol: "banknote.fill",
                value: $inputs.downPaymentPercent,
                range: 0...50,
                step: 0.5,
                displayValue: "\(inputs.downPaymentPercent.formatted(.number.precision(.fractionLength(1))))%  ·  \(inputs.downPaymentAmount.asWholeCurrency)",
                tint: Theme.accentSecondary
            )

            SliderRow(
                title: "Interest Rate",
                symbol: "percent",
                value: $inputs.interestRate,
                range: 0...15,
                step: 0.125,
                displayValue: inputs.interestRate.asPercent
            )

            marketRateRow

            termPicker

            Divider().overlay(Theme.cardBorder)

            zipLookupRow

            SliderRow(
                title: "Property Tax",
                symbol: "building.2.fill",
                value: $inputs.propertyTaxRate,
                range: 0...3,
                step: 0.05,
                displayValue: "\(inputs.propertyTaxRate.formatted(.number.precision(.fractionLength(2))))% / yr",
                tint: Theme.gold
            )

            SliderRow(
                title: "Home Insurance",
                symbol: "shield.fill",
                value: $inputs.annualInsurance,
                range: 0...10_000,
                step: 100,
                displayValue: "\(inputs.annualInsurance.asWholeCurrency) / yr",
                tint: Theme.gold
            )

            SliderRow(
                title: "HOA Dues",
                symbol: "houses.fill",
                value: $inputs.monthlyHOA,
                range: 0...2_000,
                step: 25,
                displayValue: "\(inputs.monthlyHOA.asWholeCurrency) / mo",
                tint: Theme.gold
            )

            if inputs.needsPMI {
                PMIHint()
            }
        }
    }

    // Zip lookup: fills the property tax rate from the bundled dataset.
    private var zipLookupRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Label("Estimate by Zip", systemImage: "mappin.and.ellipse")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                Spacer()
                TextField("ZIP", text: $zipText)
                    .focused($zipFocused)
                    .keyboardType(.numberPad)
                    .textInputAutocapitalization(.never)
                    .frame(width: 80)
                    .multilineTextAlignment(.center)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .onSubmit(lookupZip)

                Button("Look Up", action: lookupZip)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.background)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Theme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .buttonStyle(.plain)
            }

            if let message = zipMessage {
                Text(message.text)
                    .font(.caption)
                    .foregroundStyle(messageColor(message.kind))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func messageColor(_ kind: ZipMessage.Kind) -> Color {
        switch kind {
        case .found: return Theme.accent
        case .notFound: return Theme.gold
        case .failed: return Theme.danger
        }
    }

    // Latest weekly market rate from Freddie Mac, fetched live.
    private var marketRateRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Label("Market Rate", systemImage: "waveform.path.ecg")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                Spacer()

                if isFetchingRate {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Button {
                        fetchMarketRate()
                    } label: {
                        Text(marketRate == nil ? "Fetch Latest" : "Refresh")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Theme.accent.opacity(0.14))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isFetchingRate)
                }
            }

            if let marketRate {
                HStack(spacing: 8) {
                    Text("30-yr fixed avg: \(marketRate.rate.formatted(.number.precision(.fractionLength(2))))%  ·  wk of \(marketRate.date.formatted(.dateTime.month().day().year()))")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Button {
                        withAnimation(.snappy) {
                            inputs.interestRate = (marketRate.rate * 8).rounded() / 8
                        }
                    } label: {
                        Text("Use It")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.background)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Theme.accent)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            } else if let rateError {
                Text(rateError)
                    .font(.caption)
                    .foregroundStyle(Theme.danger)
            } else {
                Text("Weekly US average from Freddie Mac's Mortgage Market Survey.")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func fetchMarketRate() {
        isFetchingRate = true
        rateError = nil
        Task {
            do {
                let fetched = try await MarketRateService.fetchLatest30YearFixed()
                marketRate = fetched
            } catch {
                rateError = "Couldn't fetch the latest rate — check your connection and try again."
            }
            isFetchingRate = false
        }
    }

    private func lookupZip() {
        zipFocused = false // dismiss the keyboard so the result message is visible
        if let result = ZipTaxStore.shared.lookup(zip: zipText) {
            withAnimation(.snappy) {
                inputs.propertyTaxRate = result.estimatedRate
            }
            let place = result.city.isEmpty ? result.stateName : "\(result.city), \(result.stateCode)"
            zipMessage = ZipMessage(
                kind: .found,
                text: "\(place) — estimated \(result.estimatedRate.formatted(.number.precision(.fractionLength(2))))% / yr (state estimate). Apply your local rate if you know it."
            )
        } else if zipText.trimmingCharacters(in: .whitespaces).count == 5 {
            zipMessage = ZipMessage(
                kind: .notFound,
                text: "That ZIP isn't recognized — check the digits, or set the tax rate slider manually."
            )
        } else {
            zipMessage = ZipMessage(kind: .failed, text: "Enter a 5-digit ZIP code.")
        }
    }

    private var termPicker: some View {
        VStack(spacing: 8) {
            HStack {
                Label("Loan Term", systemImage: "calendar")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                Spacer()
            }
            HStack(spacing: 8) {
                ForEach([15, 20, 30], id: \.self) { years in
                let isSelected = inputs.loanTermYears == years
                Button {
                    withAnimation(.snappy) { inputs.loanTermYears = years }
                } label: {
                    Text("\(years) yr")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(isSelected ? Theme.accent.opacity(0.18) : Color.white.opacity(0.05))
                        .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct PMIHint: View {
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(Theme.gold)
            Text("PMI included — required below 20% down. It usually falls off once you reach 20% equity.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.gold.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

#Preview {
    ContentView()
}