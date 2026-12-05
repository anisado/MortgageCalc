//
//  HeroCard.swift
//  MortgageCalc
//
//  The big monthly-payment card at the top of the screen.
//

import SwiftUI

struct HeroCard: View {
    let inputs: MortgageInputs
    let result: MortgageResult

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text("ESTIMATED MONTHLY PAYMENT")
                    .font(.caption.weight(.semibold))
                    .tracking(1.5)
                    .foregroundStyle(Theme.textSecondary)

                Text(result.totalMonthly.asCurrency)
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: result.totalMonthly))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Theme.accent, Theme.accentSecondary],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)

                if inputs.needsPMI {
                    Text("includes \(result.monthlyPMI.asCurrency)/mo PMI")
                        .font(.caption)
                        .foregroundStyle(Theme.gold)
                } else {
                    Text("principal, interest, taxes & insurance")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity)

            Divider().overlay(Theme.cardBorder)

            HStack(spacing: 0) {
                heroStat(title: "Loan Amount", value: inputs.loanAmount.asWholeCurrency)
                heroStat(title: "Down Payment", value: inputs.downPaymentAmount.asWholeCurrency)
                heroStat(
                    title: "Paid Off",
                    value: result.payoffDate.formatted(.dateTime.year()),
                    isLast: true
                )
            }
        }
        .padding(20)
        .background(Theme.heroGradient)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Theme.accent.opacity(0.35), Theme.cardBorder],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: Theme.accent.opacity(0.12), radius: 24, y: 12)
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
}