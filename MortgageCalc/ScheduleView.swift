//
//  ScheduleView.swift
//  MortgageCalc
//
//  Year-by-year amortization schedule.
//

import SwiftUI

struct ScheduleView: View {
    let result: MortgageResult

    var body: some View {
        Card(padding: 0) {
            HStack {
                CardTitle(title: "Yearly Schedule", systemImage: "list.bullet.rectangle.fill")
                    .padding(.horizontal, 16)
                Spacer()
            }
            .padding(.top, 16)

            // Column headers
            HStack(spacing: 0) {
                Text("Year")
                    .frame(width: 64, alignment: .leading)
                Spacer()
                Text("Principal")
                    .frame(width: 90, alignment: .trailing)
                Text("Interest")
                    .frame(width: 90, alignment: .trailing)
                Text("Balance")
                    .frame(width: 100, alignment: .trailing)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            Divider().overlay(Theme.cardBorder)

            LazyVStack(spacing: 0) {
                ForEach(result.yearly) { summary in
                    row(summary)
                    if summary.id != result.yearly.last?.id {
                        Divider()
                            .overlay(Theme.cardBorder)
                            .padding(.leading, 16)
                    }
                }
            }
            .padding(.bottom, 8)
        }
    }

    private func row(_ summary: YearlySummary) -> some View {
        HStack(spacing: 0) {
            Text("\(summary.id)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.accent)
                .frame(width: 64, alignment: .leading)
            Spacer()
            Text(summary.principalPaid.asWholeCurrency)
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.text)
                .frame(width: 90, alignment: .trailing)
            Text(summary.interestPaid.asWholeCurrency)
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 90, alignment: .trailing)
            Text(summary.endBalance.asWholeCurrency)
                .font(.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(Theme.text.opacity(0.85))
                .frame(width: 100, alignment: .trailing)
        }
        .padding(.vertical, 9)
        .padding(.trailing, 16)
    }
}