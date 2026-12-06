//
//  PaymentCharts.swift
//  MortgageCalc
//
//  Extra charts: principal-vs-interest shift over the loan,
//  and a 15/20/30-year term comparison.
//

import SwiftUI
import Charts

// MARK: - Principal vs interest over time

struct PrincipalInterestChartView: View {
    let result: MortgageResult

    private struct Point: Identifiable {
        let id: String
        let year: Int
        let value: Double
        let series: String
    }

    private var points: [Point] {
        result.yearly.flatMap { summary in
            [
                Point(id: "p\(summary.id)", year: summary.id, value: summary.principalPaid, series: "Principal"),
                Point(id: "i\(summary.id)", year: summary.id, value: summary.interestPaid, series: "Interest"),
            ]
        }
    }

    /// First year where more of each payment goes to principal than interest.
    private var crossoverYear: Int? {
        result.yearly.first { $0.principalPaid > $0.interestPaid }?.id
    }

    var body: some View {
        Card {
            CardTitle(title: "Principal vs Interest", systemImage: "chart.bar.stacked")

            Chart(points) { point in
                AreaMark(
                    x: .value("Year", point.year),
                    y: .value("Paid per year", point.value)
                )
                .foregroundStyle(by: .value("Series", point.series))
                .interpolationMethod(.monotone)
            }
            .chartForegroundStyleScale([
                "Principal": Theme.accent,
                "Interest": Theme.danger,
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
                            Text("\(year)")
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }
            .frame(height: 200)

            HStack(spacing: 16) {
                legendDot(color: Theme.accent, label: "Principal")
                legendDot(color: Theme.danger, label: "Interest")
            }
            .font(.caption)
            .foregroundStyle(Theme.textSecondary)

            if let year = crossoverYear {
                Text("Early payments are mostly interest. Principal takes the lead in year \(year).")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
        }
    }
}

// MARK: - Term comparison

struct TermComparisonView: View {
    @Binding var inputs: MortgageInputs

    private struct TermRow: Identifiable {
        let id: Int                    // years
        let monthly: Double
        let totalInterest: Double
        let totalCost: Double
    }

    private static let terms = [15, 20, 30]

    private var rows: [TermRow] {
        Self.terms.map { years in
            var i = inputs
            i.loanTermYears = years
            let r = MortgageEngine.calculate(inputs: i)
            return TermRow(id: years, monthly: r.totalMonthly, totalInterest: r.totalInterest, totalCost: r.totalCostOfLoan)
        }
    }

    private var selected: TermRow? {
        rows.first { $0.id == inputs.loanTermYears }
    }

    var body: some View {
        Card {
            CardTitle(title: "Compare Loan Terms", systemImage: "chart.bar.xaxis")

            Chart(rows) { row in
                BarMark(
                    x: .value("Term", "\(row.id) yr"),
                    y: .value("Monthly", row.monthly)
                )
                .foregroundStyle(row.id == inputs.loanTermYears ? Theme.accent : Theme.text.opacity(0.15))
                .cornerRadius(6)
                .annotation(position: .top) {
                    Text(row.monthly.asWholeCurrency)
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(row.id == inputs.loanTermYears ? Theme.accent : Theme.textSecondary)
                }
            }
            .chartLegend(.hidden)
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel {
                        if let term = value.as(String.self) {
                            Text(term)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }
            .frame(height: 140)

            VStack(spacing: 10) {
                ForEach(rows) { row in
                    Button {
                        withAnimation(.snappy) { inputs.loanTermYears = row.id }
                    } label: {
                        HStack(spacing: 10) {
                            Text("\(row.id) yr")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(row.id == inputs.loanTermYears ? Theme.accent : Theme.text)
                                .frame(width: 48, alignment: .leading)

                            // Interest relative to the most expensive term.
                            GeometryReader { geo in
                                let maxInterest = rows.map(\.totalInterest).max() ?? 1
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(row.id == inputs.loanTermYears ? Theme.danger : Theme.danger.opacity(0.45))
                                    .frame(width: max(4, geo.size.width * row.totalInterest / maxInterest), height: 6)
                                    .frame(maxHeight: .infinity, alignment: .center)
                            }

                            VStack(alignment: .trailing, spacing: 1) {
                                Text("\(row.totalInterest.asWholeCurrency) interest")
                                    .font(.caption.weight(.medium).monospacedDigit())
                                    .foregroundStyle(Theme.text)
                                if row.id != 30, let longest = rows.last {
                                    Text("saves \((longest.totalInterest - row.totalInterest).asWholeCurrency)")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(Theme.accent)
                                } else {
                                    Text(" ")
                                        .font(.caption2)
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            if let selected, selected.id != 30, let longest = rows.last {
                Text("A \(selected.id)-year term costs \((selected.monthly - longest.monthly).asWholeCurrency) more per month than 30 years but saves \((longest.totalInterest - selected.totalInterest).asWholeCurrency) in interest.")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}
