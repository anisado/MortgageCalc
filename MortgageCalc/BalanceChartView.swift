//
//  BalanceChartView.swift
//  MortgageCalc
//
//  Loan balance + equity over time, drawn with Swift Charts.
//

import SwiftUI
import Charts

struct BalanceChartView: View {
    let inputs: MortgageInputs
    let result: MortgageResult

    private struct Point: Identifiable {
        let id: Int          // unique across both series: year for balance, year + 1000 for equity
        let year: Int
        let value: Double
        let series: String
    }

    private var points: [Point] {
        var pts: [Point] = []
        pts.append(Point(id: 0, year: 0, value: inputs.loanAmount, series: "Loan balance"))
        pts.append(Point(id: 1000, year: 0, value: inputs.downPaymentAmount, series: "Equity"))
        for summary in result.yearly {
            pts.append(Point(id: summary.id, year: summary.id, value: summary.endBalance, series: "Loan balance"))
            pts.append(Point(id: summary.id + 1000, year: summary.id, value: inputs.homePrice - summary.endBalance, series: "Equity"))
        }
        return pts
    }

    private var midPoint: Point? {
        guard let last = points.last(where: { $0.series == "Loan balance" }), last.year > 2 else { return nil }
        let midYear = last.year / 2
        return points.first { $0.series == "Equity" && $0.year == midYear }
    }

    var body: some View {
        Card {
            CardTitle(title: "Balance & Equity Over Time", systemImage: "chart.xyaxis.line")

            Chart(points) { point in
                if point.series == "Loan balance" {
                    AreaMark(
                        x: .value("Year", point.year),
                        y: .value("Amount", point.value),
                        series: .value("Series", point.series)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Theme.danger.opacity(0.30), Theme.danger.opacity(0.03)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.monotone)
                }

                LineMark(
                    x: .value("Year", point.year),
                    y: .value("Amount", point.value),
                    series: .value("Series", point.series)
                )
                .foregroundStyle(by: .value("Series", point.series))
                .interpolationMethod(.monotone)
            }
            .chartForegroundStyleScale([
                "Equity": Theme.accent,
                "Loan balance": Theme.danger,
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
                AxisMarks(values: xAxisValues) { value in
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
            .frame(height: 220)

            HStack(spacing: 16) {
                legendDot(color: Theme.accent, label: "Equity")
                legendDot(color: Theme.danger, label: "Loan balance")
            }
            .font(.caption)
            .foregroundStyle(Theme.textSecondary)

            if let mid = midPoint {
                Text("By year \(mid.year), you'll have \(mid.value.asWholeCurrency) in home equity.")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private var xAxisValues: [Int] {
        let term = inputs.loanTermYears
        if term <= 20 { return Array(stride(from: 0, through: term, by: 5)) }
        return Array(stride(from: 0, through: term, by: 10))
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
        }
    }
}