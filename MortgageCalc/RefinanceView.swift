//
//  RefinanceView.swift
//  MortgageCalc
//
//  "Is refinancing worth it?" — compares the current loan against
//  a new offer: monthly savings, break-even, and lifetime cost.
//

import SwiftUI
import Charts

struct RefinanceView: View {
    @Binding var inputs: RefinanceInputs
    /// The loan configured in Payment mode — used by "fill" to seed the current loan.
    let purchaseLoan: MortgageInputs
    let marketRate: MarketRate?
    let isFetchingRate: Bool
    let rateError: String?
    let onFetchRate: () -> Void

    private var result: RefinanceResult {
        RefinanceEngine.calculate(inputs: inputs)
    }

    var body: some View {
        VStack(spacing: 16) {
            heroCard
            currentLoanCard
            newLoanCard
            if let keep = result.keepPayment {
                keepPaymentCard(keep)
            }
            comparisonCard
            breakEvenCard
            disclaimer
                .padding(.bottom, 24)
        }
    }

    // MARK: - Hero verdict

    // MARK: - Verdict

    /// An explicit yes/no answer — the descriptive verdictText explains why.
    private enum Verdict {
        case worthIt, worthItWithCatch, onlyIfYouStay, notWorthIt

        var label: String {
            switch self {
            case .worthIt: return "Worth it"
            case .worthItWithCatch: return "Worth it — with a catch"
            case .onlyIfYouStay: return "Only if you keep it"
            case .notWorthIt: return "Not worth it"
            }
        }

        var icon: String {
            switch self {
            case .worthIt: return "checkmark.seal.fill"
            case .worthItWithCatch: return "exclamationmark.triangle.fill"
            case .onlyIfYouStay: return "hourglass"
            case .notWorthIt: return "xmark.seal.fill"
            }
        }

        var color: Color {
            switch self {
            case .worthIt: return Theme.accent
            case .worthItWithCatch, .onlyIfYouStay: return Theme.gold
            case .notWorthIt: return Theme.danger
            }
        }
    }

    private var verdict: Verdict {
        let stayMonths = Int(inputs.yearsKeeping * 12)
        if result.monthlySavings > 0 {
            if let be = result.breakEvenMonths, be > stayMonths {
                return .onlyIfYouStay
            }
            // Wins monthly, but the term reset costs more lifetime interest.
            if result.lifetimeSavings < 0 && result.payoffShiftYears > 0 {
                return .worthItWithCatch
            }
            return .worthIt
        }
        // Higher payment can still win — e.g. shortening to a 15-yr term.
        if result.lifetimeSavings > 0 {
            return .worthItWithCatch
        }
        return .notWorthIt
    }

    private var heroCard: some View {
        VStack(spacing: 16) {
            HStack(spacing: 7) {
                Image(systemName: verdict.icon)
                    .font(.callout)
                Text(verdict.label)
                    .font(.subheadline.weight(.bold))
            }
            .foregroundStyle(verdict.color)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(verdict.color.opacity(0.12))
            .clipShape(Capsule())

            VStack(spacing: 4) {
                Text(result.monthlySavings >= 0 ? "MONTHLY SAVINGS" : "MONTHLY INCREASE")
                    .font(.caption.weight(.semibold))
                    .tracking(1.5)
                    .foregroundStyle(Theme.textSecondary)

                Text(abs(result.monthlySavings).asCurrency)
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: abs(result.monthlySavings)))
                    .foregroundStyle(
                        LinearGradient(
                            colors: result.monthlySavings >= 0
                                ? [Theme.accent, Theme.accentSecondary]
                                : [Theme.danger, Theme.gold],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)

                Text(verdictText)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                if let target = result.targetRate {
                    HStack(spacing: 6) {
                        Image(systemName: "scope")
                            .font(.caption)
                        Text("Any offer below **\(target.asPercent)** beats your loan over \(Int(inputs.yearsKeeping)) yr")
                            .font(.caption)
                    }
                    .foregroundStyle(Theme.accentSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Theme.accentSecondary.opacity(0.1))
                    .clipShape(Capsule())
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "scope")
                            .font(.caption)
                        Text("No refi rate wins within \(Int(inputs.yearsKeeping)) yr at these costs")
                            .font(.caption)
                    }
                    .foregroundStyle(Theme.danger)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Theme.danger.opacity(0.1))
                    .clipShape(Capsule())
                }
            }
            .frame(maxWidth: .infinity)

            Divider().overlay(Theme.cardBorder)

            HStack(spacing: 0) {
                heroStat(title: "Break-Even", value: breakEvenLabel)
                heroStat(
                    title: "Net in \(Int(inputs.yearsKeeping)) yr",
                    value: result.staySavings.asWholeCurrency
                )
                heroStat(title: "Lifetime", value: result.lifetimeSavings.asWholeCurrency, isLast: true)
            }
        }
        .padding(20)
        .background(Theme.heroGradient)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Theme.gold.opacity(0.35), Theme.cardBorder],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: Theme.gold.opacity(0.12), radius: 24, y: 12)
    }

    private var verdictText: String {
        let stayMonths = Int(inputs.yearsKeeping * 12)
        if result.monthlySavings > 0 {
            guard let breakEven = result.breakEvenMonths else {
                return "no closing costs — saves money from day one"
            }
            if breakEven <= stayMonths {
                if result.lifetimeSavings < 0 && result.payoffShiftYears > 0 {
                    return "costs recouped in \(breakEven) months — but the term reset adds \(result.payoffShiftYears) yr and \(abs(result.lifetimeSavings).asWholeCurrency) interest"
                }
                return "closing costs recouped in \(breakEven) months"
            }
            return "only pays off if you keep the loan past \(breakEven) months"
        }
        if result.lifetimeSavings > 0 {
            return "higher payment, but saves \(result.lifetimeSavings.asWholeCurrency) in interest overall"
        }
        return "this offer doesn't beat your current loan"
    }

    /// The resolved current balance — direct entry or derived from original terms.
    private var resolvedBalance: Double {
        inputs.deriveFromOriginal
            ? RefinanceEngine.derivedCurrentLoan(inputs: inputs).balance
            : inputs.currentBalance
    }

    /// e.g. "1.50% · $5,250" — points percent plus its dollar cost.
    private var pointsLabel: String {
        if inputs.pointsPercent <= 0 { return "None" }
        let dollars = resolvedBalance * inputs.pointsPercent / 100
        return "\(inputs.pointsPercent.formatted(.number.precision(.fractionLength(2))))% · \(dollars.asWholeCurrency)"
    }

    private var breakEvenLabel: String {
        if result.monthlySavings <= 0 { return "—" }
        guard let months = result.breakEvenMonths else { return "Instant" }
        if months < 24 { return "\(months) mo" }
        return "\(months / 12) yr \(months % 12) mo"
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

    private var currentLoanCard: some View {
        Card {
            HStack {
                CardTitle(title: "Current Loan", systemImage: "doc.text.fill")
                Spacer()
                Button {
                    withAnimation(.snappy) {
                        inputs.currentBalance = (purchaseLoan.loanAmount / 5_000).rounded() * 5_000
                        inputs.currentRate = (purchaseLoan.interestRate * 8).rounded() / 8
                        inputs.yearsRemaining = Double(purchaseLoan.loanTermYears)
                        inputs.deriveFromOriginal = false
                    }
                } label: {
                    Text("Fill from Payment")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.accent.opacity(0.12))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                ForEach([("My Balance", false), ("Original Terms", true)], id: \.1) { label, derived in
                    let isSelected = inputs.deriveFromOriginal == derived
                    Button {
                        withAnimation(.snappy) { inputs.deriveFromOriginal = derived }
                    } label: {
                        Text(label)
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

            if inputs.deriveFromOriginal {
                SliderRow(
                    title: "Original Loan",
                    symbol: "doc.text.fill",
                    value: $inputs.originalLoanAmount,
                    range: 20_000...2_000_000,
                    step: 5_000,
                    displayValue: inputs.originalLoanAmount.asWholeCurrency,
                    tint: Theme.danger
                )

                HStack(spacing: 8) {
                    ForEach([15, 20, 30], id: \.self) { years in
                        let isSelected = inputs.originalTermYears == years
                        Button {
                            withAnimation(.snappy) { inputs.originalTermYears = years }
                        } label: {
                            Text("\(years) yr")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(isSelected ? Theme.danger.opacity(0.18) : Color.white.opacity(0.05))
                                .foregroundStyle(isSelected ? Theme.danger : Theme.textSecondary)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }

                SliderRow(
                    title: "Started",
                    symbol: "calendar.badge.clock",
                    value: $inputs.yearsSinceStart,
                    range: 0...Double(max(1, inputs.originalTermYears - 1)),
                    step: 1,
                    displayValue: "\(Int(inputs.yearsSinceStart)) yr ago",
                    tint: Theme.danger
                )

                SliderRow(
                    title: "Current Rate",
                    symbol: "percent",
                    value: $inputs.currentRate,
                    range: 0...15,
                    step: 0.125,
                    displayValue: inputs.currentRate.asPercent,
                    tint: Theme.danger
                )

                let derived = RefinanceEngine.derivedCurrentLoan(inputs: inputs)
                HStack {
                    Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                        .foregroundStyle(Theme.accentSecondary)
                    Text("Estimated today: \(derived.balance.asWholeCurrency) left · \(derived.monthsRemaining / 12) yr \(derived.monthsRemaining % 12) mo remaining")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.accentSecondary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                SliderRow(
                    title: "Remaining Balance",
                    symbol: "banknote.fill",
                    value: $inputs.currentBalance,
                    range: 10_000...2_000_000,
                    step: 5_000,
                    displayValue: inputs.currentBalance.asWholeCurrency
                )

                SliderRow(
                    title: "Current Rate",
                    symbol: "percent",
                    value: $inputs.currentRate,
                    range: 0...15,
                    step: 0.125,
                    displayValue: inputs.currentRate.asPercent,
                    tint: Theme.danger
                )

                SliderRow(
                    title: "Years Remaining",
                    symbol: "calendar",
                    value: $inputs.yearsRemaining,
                    range: 1...35,
                    step: 1,
                    displayValue: "\(Int(inputs.yearsRemaining)) yr",
                    tint: Theme.danger
                )
            }
        }
    }

    private var newLoanCard: some View {
        Card {
            CardTitle(title: "Refinance Offer", systemImage: "arrow.triangle.swap")

            SliderRow(
                title: "New Rate",
                symbol: "percent",
                value: $inputs.newRate,
                range: 0...15,
                step: 0.125,
                displayValue: inputs.newRate.asPercent
            )

            MarketRateRow(
                marketRate: marketRate,
                isFetching: isFetchingRate,
                error: rateError,
                onFetch: onFetchRate,
                onUse: { inputs.newRate = $0 }
            )

            termPicker

            SliderRow(
                title: "Fixed Fees",
                symbol: "dollarsign.circle.fill",
                value: $inputs.closingCosts,
                range: 0...25_000,
                step: 250,
                displayValue: inputs.closingCosts.asWholeCurrency,
                tint: Theme.gold
            )

            SliderRow(
                title: "Discount Points",
                symbol: "percent",
                value: $inputs.pointsPercent,
                range: 0...4,
                step: 0.25,
                displayValue: pointsLabel,
                tint: Theme.gold
            )

            SliderRow(
                title: "Lender Credit",
                symbol: "minus.circle.fill",
                value: $inputs.lenderCredit,
                range: 0...15_000,
                step: 250,
                displayValue: "-\(inputs.lenderCredit.asWholeCurrency)",
                tint: Theme.accent
            )

            HStack {
                Text("Total closing cost")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Text(result.effectiveClosingCosts.asWholeCurrency)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.gold)
            }

            Toggle(isOn: $inputs.rollCostsIntoLoan) {
                Label("Roll costs into the loan", systemImage: "arrow.up.doc.fill")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
            }
            .tint(Theme.accent)

            SliderRow(
                title: "You'll Keep It",
                symbol: "hourglass",
                value: $inputs.yearsKeeping,
                range: 1...30,
                step: 1,
                displayValue: "\(Int(inputs.yearsKeeping)) yr",
                tint: Theme.accentSecondary
            )
        }
    }

    private var termPicker: some View {
        VStack(spacing: 8) {
            HStack {
                Label("New Term", systemImage: "calendar")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                Spacer()
            }
            HStack(spacing: 8) {
                ForEach([15, 20, 30], id: \.self) { years in
                let isSelected = inputs.newTermYears == years
                Button {
                    withAnimation(.snappy) { inputs.newTermYears = years }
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

    // MARK: - Side-by-side comparison

    private var comparisonCard: some View {
        Card {
            CardTitle(title: "Current vs New", systemImage: "rectangle.split.2x1.fill")

            HStack(spacing: 0) {
                Text("")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Current")
                    .frame(width: 95, alignment: .trailing)
                Text("New")
                    .frame(width: 95, alignment: .trailing)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)

            comparisonRow("Rate",
                          current: inputs.currentRate.asPercent,
                          new: inputs.newRate.asPercent)
            comparisonRow("Payment",
                          current: result.currentPI.asWholeCurrency + "/mo",
                          new: result.newPI.asWholeCurrency + "/mo")
            comparisonRow("Loan",
                          current: inputs.currentBalance.asWholeCurrency,
                          new: result.newLoanAmount.asWholeCurrency)
            comparisonRow("Interest",
                          current: result.currentRemainingInterest.asWholeCurrency,
                          new: result.newTotalInterest.asWholeCurrency,
                          highlight: true)
            comparisonRow("Paid Off",
                          current: payoffYear(months: result.monthsRemaining),
                          new: payoffYear(months: inputs.newTermYears * 12))

            if result.payoffShiftYears > 0 {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.gold)
                    Text("Refinancing restarts the clock — payoff moves out \(result.payoffShiftYears) years.")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.gold.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private func payoffYear(months: Int) -> String {
        (Calendar.current.date(byAdding: .month, value: months, to: .now) ?? .now)
            .formatted(.dateTime.year())
    }

    private func comparisonRow(_ title: String, current: String, new: String, highlight: Bool = false) -> some View {
        HStack(spacing: 0) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(current)
                .font(.subheadline.weight(.medium).monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 95, alignment: .trailing)
            Text(new)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(highlight ? (result.lifetimeSavings >= 0 ? Theme.accent : Theme.danger) : .white)
                .frame(width: 95, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }

    // MARK: - "Keep paying the same" smart move

    /// Refinancing to a lower payment is good — but paying the old amount on
    /// the new loan applies the difference straight to principal.
    private func keepPaymentCard(_ keep: RefinanceResult.KeepPaymentResult) -> some View {
        Card {
            CardTitle(title: "The Smart Move", systemImage: "bolt.fill")

            Text("Keep paying your current \(result.currentPI.asWholeCurrency)/mo instead of the new \(result.newPI.asWholeCurrency)/mo — the extra \(result.monthlySavings.asWholeCurrency) goes straight to principal.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 0) {
                heroStat(
                    title: "Paid Off",
                    value: keep.payoffDate.formatted(.dateTime.month(.abbreviated).year())
                )
                heroStat(
                    title: "vs Current Loan",
                    value: keepEarlyLabel(keep)
                )
                heroStat(
                    title: "Total Saved",
                    value: keep.totalSavings.asWholeCurrency,
                    isLast: true
                )
            }
            .padding(.vertical, 4)

            if keep.totalSavings > result.staySavings {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lightbulb.fill")
                        .foregroundStyle(Theme.accent)
                    Text("Better than pocketing the savings — the term reset disappears and total interest drops further.")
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

    private func keepEarlyLabel(_ keep: RefinanceResult.KeepPaymentResult) -> String {
        if keep.monthsEarly <= 0 { return "Same date" }
        let years = keep.monthsEarly / 12, months = keep.monthsEarly % 12
        if years == 0 { return "\(months) mo early" }
        if months == 0 { return "\(years) yr early" }
        return "\(years)y \(months)m early"
    }

    // MARK: - Break-even chart

    private var breakEvenCard: some View {
        Card {
            CardTitle(title: "Cumulative Savings", systemImage: "chart.line.uptrend.xyaxis")

            Chart {
                ForEach(result.cumulative) { point in
                    LineMark(
                        x: .value("Months", point.id),
                        y: .value("Saved", point.saved)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(Theme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                }

                RuleMark(y: .value("Zero", 0))
                    .foregroundStyle(Theme.textSecondary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))

                if let breakEven = result.breakEvenMonths, breakEven <= inputs.newTermYears * 12 {
                    PointMark(
                        x: .value("Months", breakEven),
                        y: .value("Saved", 0)
                    )
                    .foregroundStyle(Theme.gold)
                    .symbolSize(70)
                }
            }
            .chartLegend(.hidden)
            .chartXAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let months = value.as(Int.self) {
                            Text(months == 0 ? "Now" : "Yr \(months / 12)")
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }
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
            .frame(height: 200)

            if result.monthlySavings > 0 {
                Text("The line starts at -\(result.effectiveClosingCosts.asWholeCurrency) (total closing cost) and climbs by your monthly savings. It crosses zero at break-even.")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                Text("The new payment is higher, so cumulative savings never turn positive — unless you're shortening the term to cut interest.")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    // MARK: - Disclaimer

    private var disclaimer: some View {
        Text("Compares loan principal and interest only — taxes and insurance don't change when you refinance. Actual offers depend on credit, equity, and lender fees.")
            .font(.caption2)
            .foregroundStyle(Theme.textSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}

#Preview {
    @Previewable @State var inputs = RefinanceInputs()
    ZStack {
        Theme.background.ignoresSafeArea()
        ScrollView {
            RefinanceView(
                inputs: $inputs,
                purchaseLoan: MortgageInputs(),
                marketRate: nil,
                isFetchingRate: false,
                rateError: nil,
                onFetchRate: {}
            )
            .padding(.horizontal, 16)
        }
    }
    .preferredColorScheme(.dark)
}
