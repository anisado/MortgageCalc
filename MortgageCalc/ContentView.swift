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
    @State private var refiInputs = RefinanceInputs()
    @State private var payoffInputs = PayoffInputs()
    @State private var mode: AppMode = .payment
    @State private var section: ResultSection = .breakdown
    @State private var zipText = ""
    @State private var zipMessage: ZipMessage?
    @State private var marketRate: MarketRate?
    @State private var isFetchingRate = false
    @State private var rateError: String?
    @State private var shareItem: ShareItem?
    @State private var showSettings = false
    @AppStorage("appTheme") private var appTheme: AppTheme = .system
    @FocusState private var zipFocused: Bool

    private struct ShareItem: Identifiable {
        let id = UUID()
        let url: URL
    }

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
        case refinance = "Refinance"
        case payoff = "Payoff"
        var id: String { rawValue }
    }

    private var result: MortgageResult {
        MortgageEngine.calculate(inputs: inputs)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    modePicker
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                        .padding(.bottom, 10)
                        .background(Theme.background)

                    ScrollView {
                        VStack(spacing: 16) {
                            switch mode {
                            case .payment:
                                HeroCard(inputs: inputs, result: result)
                                inputsCard
                                sectionPicker
                                sectionContent
                                    .padding(.bottom, 24)
                            case .affordability:
                                AffordabilityView(loan: $inputs, inputs: $affordInputs, onApply: applyAffordability)
                            case .refinance:
                                RefinanceView(
                                    inputs: $refiInputs,
                                    purchaseLoan: inputs,
                                    marketRate: marketRate,
                                    isFetchingRate: isFetchingRate,
                                    rateError: rateError,
                                    onFetchRate: fetchMarketRate
                                )
                            case .payoff:
                                PayoffView(loan: inputs, baseline: result, inputs: $payoffInputs)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("PayMyMortgage")
                        .font(.headline)
                        .foregroundStyle(Theme.text)
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if let url = ReportExporter.generate(
                            inputs: inputs,
                            result: result,
                            affordabilityInputs: affordInputs,
                            refinanceInputs: refiInputs,
                            payoffInputs: payoffInputs
                        ) {
                            shareItem = ShareItem(url: url)
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.url])
            }
            .sheet(isPresented: $showSettings) {
                SettingsView(onResetInputs: resetInputs)
            }
        }
        .tint(Theme.accent)
        .onAppear { applyInterfaceStyle(appTheme) }
        .onChange(of: appTheme) { _, newValue in applyInterfaceStyle(newValue) }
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

    // Restores every mode's inputs to their shipped defaults.
    private func resetInputs() {
        withAnimation(.snappy) {
            inputs = MortgageInputs()
            affordInputs = AffordabilityInputs()
            refiInputs = RefinanceInputs()
            payoffInputs = PayoffInputs()
        }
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
                PMIHint(endDate: result.pmiEndDate)
            }
        }
    }

    // Zip lookup: fills the property tax rate from the bundled dataset.
    private var zipLookupRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Label("Estimate by Zip", systemImage: "mappin.and.ellipse")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.text)
                Spacer()
                TextField("ZIP", text: $zipText)
                    .focused($zipFocused)
                    .keyboardType(.numberPad)
                    .textInputAutocapitalization(.never)
                    .frame(width: 80)
                    .multilineTextAlignment(.center)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.text)
                    .padding(.vertical, 8)
                    .background(Theme.chipFill)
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
        MarketRateRow(
            marketRate: marketRate,
            isFetching: isFetchingRate,
            error: rateError,
            onFetch: fetchMarketRate,
            onUse: { inputs.interestRate = $0 }
        )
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
                    .foregroundStyle(Theme.text)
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
                        .background(isSelected ? Theme.accent.opacity(0.18) : Theme.chipFill)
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
    let endDate: Date?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(Theme.gold)
            Text("PMI included — required below 20% down. It ends around \(endDate?.formatted(.dateTime.month(.abbreviated).year()) ?? "payoff") once you reach 20% equity. The rate varies with your credit score.")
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