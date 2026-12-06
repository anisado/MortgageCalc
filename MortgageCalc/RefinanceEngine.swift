//
//  RefinanceEngine.swift
//  MortgageCalc
//
//  Compares an existing loan against a refinance offer:
//  monthly savings, break-even point, and lifetime cost.
//

import Foundation

// MARK: - Inputs

struct RefinanceInputs {
    var currentBalance: Double = 350_000   // principal still owed
    var currentRate: Double = 7.25         // annual percent
    var yearsRemaining: Double = 25        // years left on the current loan
    var newRate: Double = 6.0              // annual percent of the refi offer
    var newTermYears: Int = 30
    var closingCosts: Double = 6_000       // total fees (points, origination, title...)
    var rollCostsIntoLoan: Bool = false    // finance the costs vs. pay cash at closing
    var yearsKeeping: Double = 7           // how long they expect to keep the new loan
}

// MARK: - Result

struct RefinanceResult {
    let currentPI: Double                // current monthly principal + interest
    let newPI: Double                    // refi monthly principal + interest
    let newLoanAmount: Double            // balance (+ costs if rolled in)
    let monthlySavings: Double           // current - new; negative means it costs more
    let monthsRemaining: Int
    let currentRemainingInterest: Double // interest left to pay on the current loan
    let newTotalInterest: Double         // interest over the whole new loan
    let lifetimeSavings: Double          // currentRemainingInterest - (newInterest + costs)
    /// Months until cumulative monthly savings repay the closing costs.
    /// nil when there are no costs to recoup or savings never catch up.
    let breakEvenMonths: Int?
    /// Net benefit over `yearsKeeping` (monthly savings - closing costs).
    let staySavings: Double
    /// How many years the payoff date moves out (positive = later payoff).
    let payoffShiftYears: Int
    /// Cumulative net savings by month, for the break-even chart.
    let cumulative: [SavingsPoint]

    struct SavingsPoint: Identifiable {
        let id: Int                      // months since closing
        let saved: Double                // cumulative net savings (can be negative)
    }
}

// MARK: - Engine

enum RefinanceEngine {

    static func calculate(inputs i: RefinanceInputs, calendar: Calendar = .current) -> RefinanceResult {
        let monthsRemaining = max(1, Int(i.yearsRemaining * 12))
        let newMonths = max(1, i.newTermYears * 12)

        let currentPI = payment(principal: i.currentBalance, annualRate: i.currentRate, months: monthsRemaining)
        let newLoan = i.currentBalance + (i.rollCostsIntoLoan ? i.closingCosts : 0)
        let newPI = payment(principal: newLoan, annualRate: i.newRate, months: newMonths)
        let monthlySavings = currentPI - newPI

        let currentInterest = currentPI * Double(monthsRemaining) - i.currentBalance
        let newInterest = newPI * Double(newMonths) - newLoan
        let lifetimeSavings = currentInterest - newInterest - i.closingCosts

        let breakEvenMonths: Int? = (i.closingCosts > 0 && monthlySavings > 0)
            ? Int(ceil(i.closingCosts / monthlySavings))
            : nil

        let stayMonths = min(Int(i.yearsKeeping * 12), newMonths)
        let staySavings = monthlySavings * Double(stayMonths) - i.closingCosts

        // Sample cumulative net savings every 6 months (plus month 0).
        var cumulative: [RefinanceResult.SavingsPoint] = []
        for month in stride(from: 0, through: newMonths, by: 6) {
            cumulative.append(.init(id: month, saved: monthlySavings * Double(month) - i.closingCosts))
        }

        return RefinanceResult(
            currentPI: currentPI,
            newPI: newPI,
            newLoanAmount: newLoan,
            monthlySavings: monthlySavings,
            monthsRemaining: monthsRemaining,
            currentRemainingInterest: currentInterest,
            newTotalInterest: newInterest,
            lifetimeSavings: lifetimeSavings,
            breakEvenMonths: breakEvenMonths,
            staySavings: staySavings,
            payoffShiftYears: i.newTermYears - Int(i.yearsRemaining),
            cumulative: cumulative
        )
    }

    /// Fully-amortizing fixed-rate payment.
    static func payment(principal: Double, annualRate: Double, months: Int) -> Double {
        let monthlyRate = annualRate / 100 / 12
        if monthlyRate < 1e-9 { return principal / Double(months) }
        let factor = pow(1 + monthlyRate, Double(months))
        return principal * monthlyRate * factor / (factor - 1)
    }
}
