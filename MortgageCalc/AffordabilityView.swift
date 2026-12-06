//
//  AffordabilityView.swift
//  MortgageCalc
//
//  "How much house can I afford?" — salary, debts, and cash saved
//  become a maximum home price via lender-style DTI limits.
//

import SwiftUI

struct AffordabilityView: View {
    /// Shared loan assumptions (rate, term, tax, HOA) from the payment calculator.
    @Binding var loan: MortgageInputs
    @Binding var inputs: AffordabilityInputs
    /// Called when the user wants the max price applied to the payment calculator.
    var onApply: () -> Void

    private var result: AffordabilityResult {
        AffordabilityEngine.calculate(affordability: inputs, loan: loan)
    }

    private var breakdownAtMax: MortgageResult {
        MortgageEngine.calculate(inputs: result.mortgageInputsAtMax)
    }

    /// True once personalized inputs put the payment scenario over budget.
    private var isOverBudget: Bool {
        inputs != AffordabilityInputs() && loan.homePrice > result.maxHomePrice
    }

    /// The payment calculator's price slider starts at $50K.
    private var canApply: Bool { result.maxHomePrice >= 50_000 }

    var body: some View {
        VStack(spacing: 16) {
            heroCard
            if canApply {
                applyButton
            }
            if isOverBudget {
                BudgetWarningBanner(
                    detail: "The \(loan.homePrice.asWholeCurrency) home in Payment mode is \((loan.homePrice - result.maxHomePrice).asWholeCurrency) over this estimate.",
                    actionTitle: canApply ? "Use This Price" : nil,
                    onAction: onApply
                )
            }
            incomeCard
            guidelineCard
            assumptionsCard
            if result.maxHomePrice > 0 {
                AffordabilityCurveView(loan: loan, inputs: inputs, result: result)
                incomeSplitCard
            }
            disclaimer
                .padding(.bottom, 24)
        }
    }

    // MARK: - Hero

    private var heroCard: some View {
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text("YOU CAN AFFORD UP TO")
                    .font(.caption.weight(.semibold))
                    .tracking(1.5)
                    .foregroundStyle(Theme.textSecondary)

                if result.maxHomePrice > 0 {
                    Text(result.maxHomePrice.asWholeCurrency)
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: result.maxHomePrice))
                        .foregroundStyle(Theme.accent)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)

                    Text(limitText)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    Text("—")
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.danger)

                    Text(result.limitingFactor == .noRoom
                         ? "Your debts already reach the \(Int(inputs.guideline.backEndLimit * 100))% total-debt cap for this income. Try a lower debt figure or a looser guideline."
                         : "Your \(loan.monthlyHOA.asWholeCurrency)/mo HOA dues alone exceed the \(result.monthlyHousingBudget.asWholeCurrency)/mo housing budget for this income.")
                        .font(.caption)
                        .foregroundStyle(Theme.danger)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity)

            if result.maxHomePrice > 0 {
                Divider().overlay(Theme.cardBorder)

                HStack(spacing: 0) {
                    heroStat(title: "Monthly Cost", value: result.monthlyHousingAtMax.asWholeCurrency)
                    heroStat(title: "Loan", value: result.mortgageInputsAtMax.loanAmount.asWholeCurrency)
                    heroStat(
                        title: "Down",
                        value: min(inputs.downPaymentSaved, result.maxHomePrice).asWholeCurrency,
                        isLast: true
                    )
                }
            }
        }
        .padding(20)
        .background(Theme.cardElevated)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var limitText: String {
        switch result.limitingFactor {
        case .housingCap:
            return "capped by the \(Int(inputs.guideline.frontEndLimit * 100))% housing limit"
        case .totalDebtCap:
            return "capped by your monthly debts"
        case .noRoom:
            return ""
        }
    }

    private func heroStat(title: String, value: String, isLast: Bool = false) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.text)
        }
        .frame(maxWidth: .infinity)
        .padding(.trailing, isLast ? 0 : 8)
    }

    // MARK: - Income inputs

    private static let salaryPresets: [(label: String, amount: Double)] = [
        ("$50K", 50_000),
        ("US median ≈ $84K", 83_730),
        ("$100K", 100_000),
        ("$150K", 150_000),
        ("$200K", 200_000),
    ]

    private var incomeCard: some View {
        Card {
            CardTitle(title: "Your Finances", systemImage: "person.fill")

            SliderRow(
                title: "Annual Salary",
                symbol: "dollarsign.circle.fill",
                value: $inputs.annualIncome,
                range: 0...500_000,
                step: 1_000,
                displayValue: "\(inputs.annualIncome.asWholeCurrency) / yr",
                tint: Theme.accentSecondary
            )

            salaryChips

            SliderRow(
                title: "Monthly Debts",
                symbol: "creditcard.fill",
                value: $inputs.monthlyDebts,
                range: 0...5_000,
                step: 25,
                displayValue: "\(inputs.monthlyDebts.asWholeCurrency) / mo",
                tint: Theme.danger
            )

            Text("Car loans, student loans, minimum card payments — not rent or utilities.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .padding(.top, -4)

            SliderRow(
                title: "Down Payment Saved",
                symbol: "banknote.fill",
                value: $inputs.downPaymentSaved,
                range: 0...500_000,
                step: 2_500,
                displayValue: inputs.downPaymentSaved.asWholeCurrency,
                tint: Theme.accentSecondary
            )
        }
    }

    private var salaryChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Self.salaryPresets, id: \.label) { preset in
                    let isSelected = inputs.annualIncome == preset.amount
                    Button {
                        withAnimation(.snappy) { inputs.annualIncome = preset.amount }
                    } label: {
                        Text(preset.label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(isSelected ? Theme.background : Theme.accentSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(isSelected ? Theme.accentSecondary : Theme.accentSecondary.opacity(0.12))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: - Guideline picker

    private var guidelineCard: some View {
        Card {
            CardTitle(title: "Lending Guideline", systemImage: "checkmark.shield.fill")

            HStack(spacing: 8) {
                ForEach(DTIGuideline.allCases) { option in
                    let isSelected = inputs.guideline == option
                    Button {
                        withAnimation(.snappy) { inputs.guideline = option }
                    } label: {
                        VStack(spacing: 2) {
                            Text(option.rawValue)
                                .font(.subheadline.weight(.semibold))
                            Text(option.ratioLabel)
                                .font(.caption2.monospacedDigit())
                                .opacity(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(isSelected ? Theme.accent.opacity(0.18) : Theme.chipFill)
                        .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(inputs.guideline.footnote)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)

            HStack(spacing: 0) {
                dtiBadge(title: "Housing", value: result.frontEndDTI, cap: inputs.guideline.frontEndLimit * 100)
                dtiBadge(title: "Housing + Debts", value: result.backEndDTI, cap: inputs.guideline.backEndLimit * 100, isLast: true)
            }
        }
    }

    private func dtiBadge(title: String, value: Double, cap: Double, isLast: Bool = false) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
            Text("\(value.formatted(.number.precision(.fractionLength(1))))% of \(cap.formatted(.number.precision(.fractionLength(0))))%")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(value > cap + 0.05 ? Theme.danger : Theme.text)
        }
        .frame(maxWidth: .infinity)
        .padding(.trailing, isLast ? 0 : 8)
    }

    // MARK: - Shared assumptions

    private var assumptionsCard: some View {
        Card {
            CardTitle(title: "Assumptions", systemImage: "gearshape.fill")

            HStack(spacing: 0) {
                assumption(title: "Rate", value: loan.interestRate.asPercent)
                assumption(title: "Term", value: "\(loan.loanTermYears) yr")
                assumption(title: "Tax", value: "\(loan.propertyTaxRate.formatted(.number.precision(.fractionLength(2))))%/yr")
                assumption(title: "HOA", value: "\(loan.monthlyHOA.asWholeCurrency)/mo", isLast: true)
            }

            Text("Rate, term, tax, and HOA come from your Loan Details — change them in Payment mode.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)

            SliderRow(
                title: "Home Insurance",
                symbol: "shield.fill",
                value: $inputs.insuranceRate,
                range: 0...1.5,
                step: 0.05,
                displayValue: "\(inputs.insuranceRate.formatted(.number.precision(.fractionLength(2))))% of price / yr",
                tint: Theme.gold
            )
        }
    }

    private func assumption(title: String, value: String, isLast: Bool = false) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.text)
        }
        .frame(maxWidth: .infinity)
        .padding(.trailing, isLast ? 0 : 8)
    }

    // MARK: - Income split

    private struct Slice: Identifiable {
        var id: String { name }
        let name: String
        let amount: Double
        let color: Color
        /// A shortfall is listed in the legend but not drawn in the bar.
        var inBar: Bool = true
    }

    private var slices: [Slice] {
        let gross = inputs.annualIncome / 12
        let remainder = gross - result.monthlyHousingAtMax - inputs.monthlyDebts
        return [
            Slice(name: "Housing", amount: result.monthlyHousingAtMax, color: Theme.accent),
            Slice(name: "Other debts", amount: inputs.monthlyDebts, color: Theme.gold),
            Slice(
                name: remainder >= 0 ? "Everything else" : "Shortfall",
                amount: abs(remainder),
                color: remainder >= 0 ? Theme.text.opacity(0.2) : Theme.danger,
                inBar: remainder >= 0
            ),
        ]
    }

    private var incomeSplitCard: some View {
        Card {
            CardTitle(title: "Where Your Income Goes", systemImage: "chart.bar.fill")

            GeometryReader { geo in
                let gross = inputs.annualIncome / 12
                let total = max(1, gross, result.monthlyHousingAtMax + inputs.monthlyDebts)
                HStack(spacing: 2) {
                    ForEach(slices.filter(\.inBar)) { slice in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(slice.color)
                            .frame(width: max(0, geo.size.width * slice.amount / total))
                    }
                }
            }
            .frame(height: 10)

            VStack(spacing: 10) {
                ForEach(slices) { slice in
                    HStack(spacing: 10) {
                        Circle()
                            .fill(slice.color)
                            .frame(width: 8, height: 8)
                        Text(slice.name)
                            .font(.subheadline)
                            .foregroundStyle(Theme.text)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(slice.amount.asCurrency)
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                            Text("\(slice.amount / max(1, inputs.annualIncome / 12) * 100, specifier: "%.0f")%")
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }

            if breakdownAtMax.monthlyPMI > 0 {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(Theme.gold)
                    Text("This price needs \(breakdownAtMax.monthlyPMI.asCurrency)/mo PMI — save a bigger down payment to remove it.")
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

    // MARK: - Apply + disclaimer

    private var applyButton: some View {
        Button(action: onApply) {
            Label("Use This Price in the Payment Calculator", systemImage: "arrow.right.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.background)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Theme.accent)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var disclaimer: some View {
        Text("Estimate based on debt-to-income guidelines lenders commonly use. Actual approval depends on credit, assets, and lender rules.")
            .font(.caption2)
            .foregroundStyle(Theme.textSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}

#Preview {
    @Previewable @State var loan = MortgageInputs()
    @Previewable @State var inputs = AffordabilityInputs()
    ZStack {
        Theme.background.ignoresSafeArea()
        ScrollView {
            AffordabilityView(loan: $loan, inputs: $inputs, onApply: {})
                .padding(.horizontal, 16)
        }
    }
}
