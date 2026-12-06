//
//  PayoffView.swift
//  MortgageCalc
//
//  "What if I pay extra?" — simulates extra principal, a biweekly
//  plan, and lump sums against the loan from Payment mode.
//

import SwiftUI
import Charts

struct PayoffView: View {
    let loan: MortgageInputs
    let baseline: MortgageResult
    @Binding var inputs: PayoffInputs

    private var result: PayoffResult {
        PayoffEngine.calculate(loan: loan, payoff: inputs, baseline: baseline)
    }

    var body: some View {
        VStack(spacing: 16) {
            heroCard
            inputsCard
            if inputs.hasExtras {
                chartCard
                comparisonCard
            }
            disclaimer
                .padding(.bottom, 24)
        }
    }

    // MARK: - Hero

    private var heroCard: some View {
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text("INTEREST SAVED")
                    .font(.caption.weight(.semibold))
                    .tracking(1.5)
                    .foregroundStyle(Theme.textSecondary)

                if inputs.hasExtras {
                    Text(result.interestSaved.asWholeCurrency)
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: result.interestSaved))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Theme.accent, Theme.accentSecondary],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)

                    Text(result.monthsEarly > 0
                         ? "paid off \(result.accelerated.payoffDate.formatted(.dateTime.month(.abbreviated).year())) — \(monthsEarlyLabel) sooner"
                         : "same payoff date — extras are too small to matter")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                } else {
                    Text("—")
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)

                    Text("Add an extra payment below to see how much faster you could be mortgage-free.")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity)

            if inputs.hasExtras {
                Divider().overlay(Theme.cardBorder)

                HStack(spacing: 0) {
                    heroStat(title: "Time Saved", value: monthsEarlyLabel)
                    heroStat(title: "P&I + Extras", value: "\(result.effectiveMonthlyPI.asWholeCurrency)/mo")
                    heroStat(title: "New Payoff", value: result.accelerated.payoffDate.formatted(.dateTime.year()), isLast: true)
                }
            }
        }
        .padding(20)
        .background(Theme.heroGradient)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Theme.accent.opacity(0.35), Theme.cardBorder],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: Theme.accent.opacity(0.12), radius: 24, y: 12)
    }

    private var monthsEarlyLabel: String {
        let years = result.monthsEarly / 12
        let months = result.monthsEarly % 12
        if years == 0 { return "\(months) mo" }
        if months == 0 { return "\(years) yr" }
        return "\(years) yr \(months) mo"
    }

    private func heroStat(title: String, value: String, isLast: Bool = false) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity)
        .padding(.trailing, isLast ? 0 : 8)
    }

    // MARK: - Inputs

    private static let extraPresets: [(label: String, amount: Double)] = [
        ("+$100", 100),
        ("+$200", 200),
        ("+$500", 500),
        ("+$1,000", 1_000),
    ]

    private var inputsCard: some View {
        Card {
            CardTitle(title: "Accelerate Payoff", systemImage: "forward.fill")

            SliderRow(
                title: "Extra Monthly",
                symbol: "plus.circle.fill",
                value: $inputs.extraMonthly,
                range: 0...3_000,
                step: 25,
                displayValue: "\(inputs.extraMonthly.asWholeCurrency) / mo"
            )

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Self.extraPresets, id: \.label) { preset in
                        let isSelected = inputs.extraMonthly == preset.amount
                        Button {
                            withAnimation(.snappy) { inputs.extraMonthly = preset.amount }
                        } label: {
                            Text(preset.label)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isSelected ? Theme.background : Theme.accent)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(isSelected ? Theme.accent : Theme.accent.opacity(0.12))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 2)
            }
            .scrollIndicators(.hidden)

            Toggle(isOn: $inputs.biweekly) {
                Label("Biweekly plan", systemImage: "calendar.badge.clock")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
            }
            .tint(Theme.accent)

            if inputs.biweekly {
                Text("Half a payment every two weeks — about one extra payment a year (+\((baseline.monthlyPrincipalAndInterest / 12).asWholeCurrency)/mo).")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, -4)
            }

            Divider().overlay(Theme.cardBorder)

            SliderRow(
                title: "One-Time Lump Sum",
                symbol: "banknote.fill",
                value: $inputs.lumpSum,
                range: 0...250_000,
                step: 1_000,
                displayValue: inputs.lumpSum.asWholeCurrency,
                tint: Theme.gold
            )

            if inputs.lumpSum > 0 {
                SliderRow(
                    title: "Applied in Year",
                    symbol: "calendar",
                    value: lumpSumYearBinding,
                    range: 1...Double(max(1, loan.loanTermYears)),
                    step: 1,
                    displayValue: "Year \(inputs.lumpSumYear)",
                    tint: Theme.gold
                )
            }
        }
    }

    // SliderRow works on Doubles — bridge the Int.
    private var lumpSumYearBinding: Binding<Double> {
        Binding(
            get: { Double(inputs.lumpSumYear) },
            set: { inputs.lumpSumYear = Int($0) }
        )
    }

    // MARK: - Balance comparison chart

    private var chartCard: some View {
        Card {
            CardTitle(title: "Balance: Standard vs Extras", systemImage: "chart.xyaxis.line")

            Chart(result.balancePoints) { point in
                if point.series == "With extras" {
                    AreaMark(
                        x: .value("Year", point.year),
                        y: .value("Balance", point.value),
                        series: .value("Series", point.series)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Theme.accent.opacity(0.25), Theme.accent.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.monotone)
                }

                LineMark(
                    x: .value("Year", point.year),
                    y: .value("Balance", point.value),
                    series: .value("Series", point.series)
                )
                .foregroundStyle(by: .value("Series", point.series))
                .interpolationMethod(.monotone)
            }
            .chartForegroundStyleScale([
                "With extras": Theme.accent,
                "Standard": Theme.danger,
            ])
            .chartLegend(.hidden)
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(amount.asWholeCurrency)
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let year = value.as(Int.self) {
                            Text(year == 0 ? "Now" : "\(year)")
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }
            .frame(height: 200)

            HStack(spacing: 16) {
                legendDot(color: Theme.accent, label: "With extras")
                legendDot(color: Theme.danger, label: "Standard")
            }
            .font(.caption)
            .foregroundStyle(Theme.textSecondary)
        }
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
        }
    }

    // MARK: - Side-by-side comparison

    private var comparisonCard: some View {
        Card {
            CardTitle(title: "Standard vs Accelerated", systemImage: "rectangle.split.2x1.fill")

            HStack(spacing: 0) {
                Text("")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Standard")
                    .frame(width: 90, alignment: .trailing)
                Text("Extras")
                    .frame(width: 90, alignment: .trailing)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)

            comparisonRow("Payoff",
                          standard: baseline.payoffDate.formatted(.dateTime.month(.abbreviated).year()),
                          accelerated: result.accelerated.payoffDate.formatted(.dateTime.month(.abbreviated).year()))
            comparisonRow("Interest",
                          standard: baseline.totalInterest.asWholeCurrency,
                          accelerated: result.accelerated.totalInterest.asWholeCurrency)
            comparisonRow("Months",
                          standard: "\(baseline.schedule.count)",
                          accelerated: "\(result.accelerated.schedule.count)")

            if let basePMI = result.pmiFreeMonthBaseline, let accelPMI = result.pmiFreeMonthAccelerated {
                comparisonRow("PMI until",
                              standard: pmiDate(basePMI),
                              accelerated: pmiDate(accelPMI))

                if result.pmiSaved > 0 {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Theme.accent)
                        Text("Reaching 20% equity sooner saves another \(result.pmiSaved.asWholeCurrency) in PMI.")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.accent.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }

    private func pmiDate(_ month: Int) -> String {
        (Calendar.current.date(byAdding: .month, value: month, to: .now) ?? .now)
            .formatted(.dateTime.month(.abbreviated).year())
    }

    private func comparisonRow(_ title: String, standard: String, accelerated: String) -> some View {
        HStack(spacing: 0) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(standard)
                .font(.subheadline.weight(.medium).monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 90, alignment: .trailing)
            Text(accelerated)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.accent)
                .frame(width: 90, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }

    // MARK: - Disclaimer

    private var disclaimer: some View {
        Text("Assumes extra payments go straight to principal and PMI ends at 20% equity. Biweekly savings depend on how your servicer credits payments; some lenders require requesting PMI removal or have prepayment rules.")
            .font(.caption2)
            .foregroundStyle(Theme.textSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}

#Preview {
    @Previewable @State var inputs = PayoffInputs()
    let loan = MortgageInputs()
    ZStack {
        Theme.background.ignoresSafeArea()
        ScrollView {
            PayoffView(loan: loan, baseline: MortgageEngine.calculate(inputs: loan), inputs: $inputs)
                .padding(.horizontal, 16)
        }
    }
    .preferredColorScheme(.dark)
}
