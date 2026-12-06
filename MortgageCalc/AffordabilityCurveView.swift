//
//  AffordabilityCurveView.swift
//  MortgageCalc
//
//  Line chart of max affordable price across salaries,
//  with the user's current salary marked on the curve.
//

import SwiftUI
import Charts

struct AffordabilityCurveView: View {
    let loan: MortgageInputs
    let inputs: AffordabilityInputs
    let result: AffordabilityResult

    private struct Point: Identifiable {
        let id: Int
        let salary: Double
        let price: Double
    }

    /// Sample the full salary range with current debts, down payment,
    /// guideline, and loan assumptions — the curve shifts as those change.
    private var points: [Point] {
        stride(from: 25_000.0, through: 500_000.0, by: 25_000).enumerated().map { index, salary in
            var a = inputs
            a.annualIncome = salary
            let r = AffordabilityEngine.calculate(affordability: a, loan: loan)
            return Point(id: index, salary: salary, price: r.maxHomePrice)
        }
    }

    var body: some View {
        Card {
            CardTitle(title: "Affordability by Salary", systemImage: "chart.line.uptrend.xyaxis")

            Chart {
                ForEach(points) { point in
                    LineMark(
                        x: .value("Salary", point.salary),
                        y: .value("Max price", point.price)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(Theme.accentSecondary)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))

                    AreaMark(
                        x: .value("Salary", point.salary),
                        y: .value("Max price", point.price)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Theme.accentSecondary.opacity(0.25), Theme.accentSecondary.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }

                RuleMark(x: .value("Salary", inputs.annualIncome))
                    .foregroundStyle(Theme.accent.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))

                PointMark(
                    x: .value("Salary", inputs.annualIncome),
                    y: .value("Max price", result.maxHomePrice)
                )
                .foregroundStyle(Theme.accent)
                .symbolSize(70)
            }
            .chartLegend(.hidden)
            .chartXAxis {
                AxisMarks(values: [100_000, 200_000, 300_000, 400_000, 500_000]) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let salary = value.as(Double.self) {
                            Text("$\(Int(salary / 1_000))K")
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
                        if let price = value.as(Double.self) {
                            Text(price.asWholeCurrency)
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }
            .frame(height: 200)

            Text("Max price at every salary, given your current debts, down payment, and \(inputs.guideline.rawValue.lowercased()) guideline.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
    }
}
