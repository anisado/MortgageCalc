//
//  BreakdownView.swift
//  MortgageCalc
//
//  Monthly payment breakdown with a stacked proportion bar,
//  plus lifetime-cost stats.
//

import SwiftUI

struct BreakdownView: View {
    let inputs: MortgageInputs
    let result: MortgageResult

    private struct Component: Identifiable {
        var id: String { name }
        let name: String
        let amount: Double
        let color: Color
        let symbol: String
    }

    private var components: [Component] {
        var list: [Component] = [
            Component(name: "Principal & Interest", amount: result.monthlyPrincipalAndInterest, color: Theme.accent, symbol: "building.columns.fill"),
            Component(name: "Property Tax", amount: result.monthlyPropertyTax, color: Theme.accentSecondary, symbol: "map.fill"),
            Component(name: "Insurance", amount: result.monthlyInsurance, color: Theme.gold, symbol: "shield.fill"),
        ]
        if result.monthlyHOA > 0 {
            list.append(Component(name: "HOA Dues", amount: result.monthlyHOA, color: Theme.breakdownColors[3], symbol: "houses.fill"))
        }
        if result.monthlyPMI > 0 {
            list.append(Component(name: "PMI", amount: result.monthlyPMI, color: Theme.danger, symbol: "exclamationmark.shield.fill"))
        }
        return list.filter { $0.amount > 0 }
    }

    var body: some View {
        Card {
            CardTitle(title: "Monthly Breakdown", systemImage: "chart.pie.fill")

            // Stacked proportion bar
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(components) { component in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(component.color)
                            .frame(width: max(0, geo.size.width * component.amount / result.totalMonthly))
                    }
                }
            }
            .frame(height: 10)

            VStack(spacing: 10) {
                ForEach(components) { component in
                    HStack(spacing: 10) {
                        Circle()
                            .fill(component.color)
                            .frame(width: 8, height: 8)
                        Image(systemName: component.symbol)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 20)
                        Text(component.name)
                            .font(.subheadline)
                            .foregroundStyle(.white)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(component.amount.asCurrency)
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                            Text("\(component.amount / result.totalMonthly * 100, specifier: "%.0f")%")
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }

                Divider().overlay(Theme.cardBorder)

                HStack {
                    Text("Total Monthly")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                    Spacer()
                    Text(result.totalMonthly.asCurrency)
                        .font(.headline.weight(.bold).monospacedDigit())
                        .foregroundStyle(Theme.accent)
                }
            }

            Divider().overlay(Theme.cardBorder)

            CardTitle(title: "Over the Life of the Loan", systemImage: "clock.fill")

            VStack(spacing: 10) {
                statRow("Total Interest Paid", result.totalInterest.asCurrency, tint: Theme.danger)
                statRow("Total of Principal + Interest", result.totalCostOfLoan.asWholeCurrency, tint: .white)
                statRow("Home Price", inputs.homePrice.asWholeCurrency, tint: .white)
                statRow(
                    "Interest as % of Loan",
                    (result.totalInterest / max(1, inputs.loanAmount) * 100).formatted(.number.precision(.fractionLength(1))) + "%",
                    tint: .white
                )
            }
        }
    }

    private func statRow(_ title: String, _ value: String, tint: Color) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(tint)
        }
    }
}