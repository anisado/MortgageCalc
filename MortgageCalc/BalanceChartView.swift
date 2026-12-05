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
        let id = UUID()
        let year: Int
        let balance: Double
        let equity: Double
    }

    private var points: [Point] {
        var pts = [Point(year: 0, balance: inputs.loanAmount, equity: inputs.downPaymentAmount)]
        for summary in result.yearly {
            pts.append(
                Point(
                    year: summary.id,
                    balance: summary.endBalance,
                    equity: inputs.homePrice - summary.endBalance
                )
            )
        }
        return pts
    }

    private var midPoint: Point? {
        guard let last = points.last, last.year > 2 else { return nil }
        return points[min(points.count / 2, points.count - 1)]
    }

    var body: some View {
        Card {
            CardTitle(title: "Balance & Equity Over Time", systemImage: "chart.xyaxis.line")

            Chart(points) { point in
                AreaMark(
                    x: .value("Year", point.year),
                    y: .value("Balance", point.balance)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [Theme.danger.opacity(0.35), Theme.danger.opacity(0.05)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.catmullRom)

                LineMark(
                    x: .value("Year", point.year),
                    y: .value("Balance", point.balance)
                )
                .foregroundStyle(Theme.danger)
                .interpolationMethod(.catmullRom)

                AreaMark(
                    x: .value("Year", point.year),
                    y: .value("Equity", point.equity)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [Theme.accent.opacity(0.35), Theme.accent.opacity(0.05)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.catmullRom)

                LineMark(
                    x: .value("Year", point.year),
                    y: .value("Equity", point.equity)
                )
                .foregroundStyle(Theme.accent)
                .interpolationMethod(.catmullRom)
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
                Text("By year \(mid.year), you'll have \(mid.equity.asWholeCurrency) in home equity.")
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