//
//  ReportView.swift
//  MortgageCalc
//
//  Print-friendly report pages rendered to PDF for sharing.
//  Light ink-on-white styling so it reads well printed or in email.
//

import SwiftUI

private enum Ink {
    static let text = Color(hex: 0x1A1A2E)
    static let secondary = Color(hex: 0x5A5A72)
    static let border = Color.black.opacity(0.08)
    static let accent = Color(hex: 0x0B8F5F)
    static let accentSecondary = Color(hex: 0x1D7FA8)
    static let gold = Color(hex: 0xB98A1B)
    static let danger = Color(hex: 0xC74B4B)
    static let purple = Color(hex: 0x7A5BC7)
    static let pink = Color(hex: 0xC74B9E)
}

/// US Letter at 72pt.
let reportPageSize = CGSize(width: 612, height: 792)

// MARK: - Page 1: summary

struct ReportSummaryPage: View {
    let inputs: MortgageInputs
    let result: MortgageResult

    private struct Row: Identifiable {
        var id: String { name }
        let name: String
        let amount: Double
        let color: Color
    }

    private var components: [Row] {
        var list = [
            Row(name: "Principal & Interest", amount: result.monthlyPrincipalAndInterest, color: Ink.accent),
            Row(name: "Property Tax", amount: result.monthlyPropertyTax, color: Ink.accentSecondary),
            Row(name: "Home Insurance", amount: result.monthlyInsurance, color: Ink.gold),
        ]
        if result.monthlyHOA > 0 {
            list.append(Row(name: "HOA Dues", amount: result.monthlyHOA, color: Ink.purple))
        }
        if result.monthlyPMI > 0 {
            list.append(Row(name: "PMI", amount: result.monthlyPMI, color: Ink.pink))
        }
        return list
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            // Big number
            VStack(spacing: 4) {
                Text("ESTIMATED MONTHLY PAYMENT")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.5)
                    .foregroundStyle(Ink.secondary)
                Text(result.totalMonthly.asCurrency)
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Ink.accent)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)

            Divider().overlay(Ink.border)

            // Loan facts
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                fact("Home Price", inputs.homePrice.asWholeCurrency)
                fact("Down Payment", "\(inputs.downPaymentPercent.formatted(.number.precision(.fractionLength(1))))% · \(inputs.downPaymentAmount.asWholeCurrency)")
                fact("Loan Amount", inputs.loanAmount.asWholeCurrency)
                fact("Interest Rate", inputs.interestRate.asPercent)
                fact("Term", "\(inputs.loanTermYears) years")
                fact("Paid Off", result.payoffDate.formatted(.dateTime.month(.abbreviated).year()))
            }
            .padding(.vertical, 20)

            Divider().overlay(Ink.border)

            // Monthly breakdown
            sectionTitle("Monthly Breakdown")
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(components) { c in
                        Rectangle()
                            .fill(c.color)
                            .frame(width: max(0, geo.size.width * c.amount / result.totalMonthly))
                    }
                }
            }
            .frame(height: 10)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .padding(.bottom, 12)

            ForEach(components) { c in
                HStack {
                    Circle().fill(c.color).frame(width: 7, height: 7)
                    Text(c.name).foregroundStyle(Ink.text)
                    Spacer()
                    Text(c.amount.asCurrency)
                        .monospacedDigit()
                        .foregroundStyle(Ink.text)
                    Text("\(c.amount / result.totalMonthly * 100, specifier: "%.0f")%")
                        .font(.system(size: 10))
                        .foregroundStyle(Ink.secondary)
                        .frame(width: 34, alignment: .trailing)
                }
                .font(.system(size: 12))
                .padding(.vertical, 4)
            }

            Divider().overlay(Ink.border).padding(.vertical, 12)

            // Lifetime
            sectionTitle("Over the Life of the Loan")
            lifetimeRow("Total Interest Paid", result.totalInterest.asCurrency)
            lifetimeRow("Principal + Interest", result.totalCostOfLoan.asWholeCurrency)
            lifetimeRow("Interest as % of Loan",
                        (result.totalInterest / max(1, inputs.loanAmount) * 100)
                            .formatted(.number.precision(.fractionLength(1))) + "%")

            Spacer()
            footer
        }
        .padding(40)
        .frame(width: reportPageSize.width, height: reportPageSize.height)
        .background(Color.white)
    }

    private func fact(_ title: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.system(size: 9))
                .foregroundStyle(Ink.secondary)
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Ink.text)
        }
    }

    private func lifetimeRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(Ink.secondary)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(Ink.text)
        }
        .font(.system(size: 12))
        .padding(.vertical, 4)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("PayMyMortgage")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Ink.accent)
                Text("Mortgage Payment Report")
                    .font(.system(size: 12))
                    .foregroundStyle(Ink.secondary)
            }
            Spacer()
            Text(Date.now.formatted(.dateTime.month(.abbreviated).day().year()))
                .font(.system(size: 11))
                .foregroundStyle(Ink.secondary)
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(1)
            .foregroundStyle(Ink.secondary)
            .padding(.bottom, 10)
    }

    private var footer: some View {
        Text("Estimate for informational purposes only — not financial, tax, or lending advice. Figures depend on your lender, loan terms, and local assessments. Generated by PayMyMortgage.")
            .font(.system(size: 8))
            .foregroundStyle(Ink.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}

// MARK: - Page 2: yearly schedule

struct ReportSchedulePage: View {
    let result: MortgageResult

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Yearly Amortization")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Ink.text)
                .padding(.bottom, 14)

            HStack {
                Text("Year").frame(width: 60, alignment: .leading)
                Spacer()
                Text("Principal").frame(width: 120, alignment: .trailing)
                Text("Interest").frame(width: 120, alignment: .trailing)
                Text("Balance").frame(width: 120, alignment: .trailing)
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Ink.secondary)

            Divider().overlay(Ink.border)

            ForEach(result.yearly) { y in
                HStack {
                    Text("\(y.id)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Ink.accent)
                        .frame(width: 60, alignment: .leading)
                    Spacer()
                    Text(y.principalPaid.asWholeCurrency)
                        .frame(width: 120, alignment: .trailing)
                    Text(y.interestPaid.asWholeCurrency)
                        .foregroundStyle(Ink.secondary)
                        .frame(width: 120, alignment: .trailing)
                    Text(y.endBalance.asWholeCurrency)
                        .frame(width: 120, alignment: .trailing)
                }
                .font(.system(size: 10))
                .monospacedDigit()
                .foregroundStyle(Ink.text)
                .padding(.vertical, 4)
                if y.id != result.yearly.last?.id {
                    Divider().overlay(Ink.border)
                }
            }

            Spacer()

            Text("Generated by PayMyMortgage — estimates only.")
                .font(.system(size: 8))
                .foregroundStyle(Ink.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(40)
        .frame(width: reportPageSize.width, height: reportPageSize.height)
        .background(Color.white)
    }
}
