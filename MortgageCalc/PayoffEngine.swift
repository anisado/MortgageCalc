//
//  PayoffEngine.swift
//  MortgageCalc
//
//  Simulates paying a mortgage off faster: extra monthly principal,
//  a biweekly plan (~13 payments a year), and one-time lump sums.
//

import Foundation

// MARK: - Inputs

struct PayoffInputs {
    var extraMonthly: Double = 200     // extra principal every month
    var biweekly: Bool = false         // half-payment every 2 weeks ≈ +1 payment/yr
    var lumpSum: Double = 0            // one-time principal payment
    var lumpSumYear: Int = 1           // which loan year the lump sum lands in (at its start)

    var hasExtras: Bool { extraMonthly > 0 || biweekly || lumpSum > 0 }
}

// MARK: - Result

struct PayoffResult {
    /// Full schedule with the extra payments applied.
    let accelerated: MortgageResult
    /// Months shaved off vs. the standard schedule.
    let monthsEarly: Int
    /// Interest not paid thanks to the extras.
    let interestSaved: Double
    /// PMI not paid because 20% equity arrived sooner.
    let pmiSaved: Double
    /// Month (1-based) when the balance first reaches 80% of home price.
    let pmiFreeMonthBaseline: Int?
    let pmiFreeMonthAccelerated: Int?
    /// Total monthly commitment: regular P&I + recurring extras.
    let effectiveMonthlyPI: Double
    /// Yearly balances for both paths — feeds the comparison chart.
    let balancePoints: [BalancePoint]

    struct BalancePoint: Identifiable {
        let id: Int          // unique: year, or year + 1000 for accelerated
        let year: Int
        let value: Double
        let series: String
    }
}

// MARK: - Engine

enum PayoffEngine {

    static func calculate(loan l: MortgageInputs, payoff p: PayoffInputs, baseline base: MortgageResult) -> PayoffResult {
        // Biweekly ≈ 26 half-payments a year = one extra PI payment annually,
        // modeled as PI/12 added to principal each month.
        let biweeklyExtra = p.biweekly ? base.monthlyPrincipalAndInterest / 12 : 0
        let effectiveExtra = p.extraMonthly + biweeklyExtra
        // The lump sum lands with the first payment of its year, clamped to the term.
        let lumpYear = min(max(1, p.lumpSumYear), max(1, l.loanTermYears))
        let lumpMonth = p.lumpSum > 0 ? (lumpYear - 1) * 12 + 1 : .max

        let accelerated = MortgageEngine.calculate(
            inputs: l,
            extraMonthly: effectiveExtra,
            lumpSum: p.lumpSum,
            lumpSumMonth: lumpMonth
        )

        let monthsEarly = base.schedule.count - accelerated.schedule.count

        // PMI drops once the balance reaches 80% of the original price —
        // the engine counts the months paid on each path.
        var pmiSaved = 0.0
        var pmiFreeBase: Int? = nil
        var pmiFreeAccel: Int? = nil
        if l.needsPMI {
            pmiFreeBase = base.pmiMonths
            pmiFreeAccel = accelerated.pmiMonths
            pmiSaved = Double(max(0, base.pmiMonths - accelerated.pmiMonths)) * base.monthlyPMI
        }

        // Yearly balances for both paths (year 0 starts at the loan amount).
        var points: [PayoffResult.BalancePoint] = [
            .init(id: 0, year: 0, value: l.loanAmount, series: "Standard"),
            .init(id: 1000, year: 0, value: l.loanAmount, series: "With extras"),
        ]
        for summary in base.yearly {
            points.append(.init(id: summary.id, year: summary.id, value: summary.endBalance, series: "Standard"))
        }
        for summary in accelerated.yearly {
            points.append(.init(id: summary.id + 1000, year: summary.id, value: summary.endBalance, series: "With extras"))
        }

        return PayoffResult(
            accelerated: accelerated,
            monthsEarly: monthsEarly,
            interestSaved: base.totalInterest - accelerated.totalInterest,
            pmiSaved: pmiSaved,
            pmiFreeMonthBaseline: pmiFreeBase,
            pmiFreeMonthAccelerated: pmiFreeAccel,
            effectiveMonthlyPI: base.monthlyPrincipalAndInterest + effectiveExtra,
            balancePoints: points
        )
    }
}
