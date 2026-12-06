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
            list.append(Component(name: "HOA Dues", amount: result.monthlyHOA, color: Theme.breakdownColors[3], symbol: "person.2.fill"))
        }
        if result.monthlyPMI > 0 {
            list.append(Component(name: "PMI", amount: result.monthlyPMI, color: Theme.danger, symbol: "exclamationmark.shield.fill"))
        }
        return list.filter { $0.amount > 0 }
    }

    /// Where every dollar goes across the whole loan term.
    private var lifetimeComponents: [Component] {
        let months = Double(inputs.loanTermYears * 12)
        return [
            Component(name: "Principal", amount: inputs.loanAmount, color: Theme.accent, symbol: "building.columns.fill"),
            Component(name: "Interest", amount: result.totalInterest, color: Theme.danger, symbol: "percent"),
            Component(name: "Tax", amount: result.monthlyPropertyTax * months, color: Theme.accentSecondary, symbol: "map.fill"),
            Component(name: "Insurance", amount: result.monthlyInsurance * months, color: Theme.gold, symbol: "shield.fill"),
            Component(name: "HOA", amount: result.monthlyHOA * months, color: Theme.breakdownColors[3], symbol: "person.2.fill"),
            Component(name: "PMI", amount: result.monthlyPMI * Double(result.pmiMonths), color: Color(hex: 0xE86BD0), symbol: "exclamationmark.shield.fill"),
        ].filter { $0.amount > 0 }
    }

    private var lifetimeTotal: Double {
        lifetimeComponents.reduce(0) { $0 + $1.amount }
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
                            .foregroundStyle(Theme.text)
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
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Text(result.totalMonthly.asCurrency)
                        .font(.headline.weight(.bold).monospacedDigit())
                        .foregroundStyle(Theme.accent)
                }
            }

            Divider().overlay(Theme.cardBorder)

            CardTitle(title: "Over the Life of the Loan", systemImage: "clock.fill")

            // Stacked proportion bar of total lifetime cost
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(lifetimeComponents) { component in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(component.color)
                            .frame(width: max(0, geo.size.width * component.amount / lifetimeTotal))
                    }
                }
            }
            .frame(height: 10)

            // Wrapped color legend for the lifetime bar
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 110), spacing: 8, alignment: .leading)],
                alignment: .leading,
                spacing: 6
            ) {
                ForEach(lifetimeComponents) { component in
                    HStack(spacing: 5) {
                        Circle().fill(component.color).frame(width: 7, height: 7)
                        Text("\(component.name) \(component.amount.asWholeCurrency)")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }

            VStack(spacing: 10) {
                statRow("Total Interest Paid", result.totalInterest.asCurrency, tint: Theme.danger)
                statRow("Total of Principal + Interest", result.totalCostOfLoan.asWholeCurrency, tint: Theme.text)
                statRow("Home Price", inputs.homePrice.asWholeCurrency, tint: Theme.text)
                statRow(
                    "Interest as % of Loan",
                    (result.totalInterest / max(1, inputs.loanAmount) * 100).formatted(.number.precision(.fractionLength(1))) + "%",
                    tint: Theme.text
                )
                if result.monthlyPMI > 0, let pmiEnd = result.pmiEndDate {
                    statRow(
                        "PMI until (~20% equity)",
                        pmiEnd.formatted(.dateTime.month(.abbreviated).year()),
                        tint: Theme.gold
                    )
                }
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