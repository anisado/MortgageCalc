//
//  RefinanceEngine.swift
//  MortgageCalc
//
//  Compares an existing loan against a refinance offer:
//  monthly savings, break-even point, and lifetime cost.
//  The current loan can be entered as a known balance or derived
//  from the original loan amount + origination date.
//

import Foundation

// MARK: - Inputs

struct RefinanceInputs {
    // Current loan — either entered directly or derived from original terms.
    var deriveFromOriginal: Bool = false
    var currentBalance: Double = 350_000   // principal still owed (direct entry)
    var currentRate: Double = 7.25         // annual percent
    var yearsRemaining: Double = 25        // years left (direct entry)

    // Original-terms mode: we amortize to find today's balance.
    var originalLoanAmount: Double = 400_000
    var originalTermYears: Int = 30
    var yearsSinceStart: Double = 5        // loan origination was this many years ago

    // Refinance offer
    var newRate: Double = 6.0              // annual percent of the refi offer
    var newTermYears: Int = 30
    var closingCosts: Double = 6_000       // fixed fees (origination, title, appraisal...)
    var pointsPercent: Double = 0          // discount points, % of new loan
    var lenderCredit: Double = 0           // lender credit toward costs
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
    /// Fees + points − lender credit, floored at zero.
    let effectiveClosingCosts: Double
    /// Months until cumulative monthly savings repay the closing costs.
    /// nil when there are no costs to recoup or savings never catch up.
    let breakEvenMonths: Int?
    /// Net benefit over `yearsKeeping` (monthly savings - closing costs).
    let staySavings: Double
    /// How many years the payoff date moves out (positive = later payoff).
    let payoffShiftYears: Int
    /// Cumulative net savings by month, for the break-even chart.
    let cumulative: [SavingsPoint]
    /// Highest new rate at which the refi still wins within the stay horizon —
    /// "any offer below this beats your loan." nil when no rate wins.
    let targetRate: Double?
    /// "Keep paying the old payment" scenario: apply the monthly savings to
    /// principal on the new loan. nil when the new payment isn't lower.
    let keepPayment: KeepPaymentResult?

    struct SavingsPoint: Identifiable {
        let id: Int                      // months since closing
        let saved: Double                // cumulative net savings (can be negative)
    }

    struct KeepPaymentResult {
        /// Months to pay off the new loan while paying the old payment amount.
        let monthsToPayoff: Int
        /// Months earlier than the current loan's remaining schedule.
        let monthsEarly: Int
        /// Total savings vs staying on the current loan (interest + costs accounted).
        let totalSavings: Double
        /// Date the new loan would be paid off at the old payment.
        let payoffDate: Date
    }
}

// MARK: - Engine

enum RefinanceEngine {

    static func calculate(inputs i: RefinanceInputs, calendar: Calendar = .current) -> RefinanceResult {
        // Resolve the current loan — direct entry or derived from original terms.
        let balance: Double
        let monthsRemaining: Int
        if i.deriveFromOriginal {
            let originalMonths = max(1, i.originalTermYears * 12)
            let elapsed = min(Int(i.yearsSinceStart * 12), originalMonths - 12)
            monthsRemaining = originalMonths - elapsed
            balance = remainingBalance(
                principal: i.originalLoanAmount,
                annualRate: i.currentRate,
                totalMonths: originalMonths,
                elapsedMonths: elapsed
            )
        } else {
            balance = i.currentBalance
            monthsRemaining = max(1, Int(i.yearsRemaining * 12))
        }
        let newMonths = max(1, i.newTermYears * 12)

        // Fixed fees + points on the loan amount − lender credit.
        let feeCosts = i.closingCosts + balance * i.pointsPercent / 100
        let effectiveCosts = max(0, feeCosts - i.lenderCredit)

        let currentPI = payment(principal: balance, annualRate: i.currentRate, months: monthsRemaining)
        let newLoan = balance + (i.rollCostsIntoLoan ? effectiveCosts : 0)
        let newPI = payment(principal: newLoan, annualRate: i.newRate, months: newMonths)
        let monthlySavings = currentPI - newPI

        let currentInterest = currentPI * Double(monthsRemaining) - balance
        let newInterest = newPI * Double(newMonths) - newLoan
        let lifetimeSavings = currentInterest - newInterest - effectiveCosts

        let breakEvenMonths: Int? = (effectiveCosts > 0 && monthlySavings > 0)
            ? Int(ceil(effectiveCosts / monthlySavings))
            : nil

        let stayMonths = min(Int(i.yearsKeeping * 12), newMonths)
        let staySavings = monthlySavings * Double(stayMonths) - effectiveCosts

        // Sample cumulative net savings every 6 months (plus month 0).
        var cumulative: [RefinanceResult.SavingsPoint] = []
        for month in stride(from: 0, through: newMonths, by: 6) {
            cumulative.append(.init(id: month, saved: monthlySavings * Double(month) - effectiveCosts))
        }

        // Highest new rate that still wins — must beat the current loan on
        // BOTH the stay horizon (cash flow) and lifetime (interest), so a
        // term-resetting refi at a higher rate doesn't sneak through.
        let stayRate = solveTargetRate(balance: newLoan, months: newMonths) { newPI in
            (currentPI - newPI) * Double(stayMonths) - effectiveCosts
        }
        let lifetimeRate = solveTargetRate(balance: newLoan, months: newMonths) { newPI in
            currentInterest - (newPI * Double(newMonths) - newLoan) - effectiveCosts
        }
        let targetRate = [stayRate, lifetimeRate].compactMap { $0 }.min()

        // "Keep paying the old payment" scenario — only meaningful when the
        // new required payment is lower, freeing principal each month.
        var keepPayment: RefinanceResult.KeepPaymentResult? = nil
        if monthlySavings > 0 {
            let months = monthsToPayoff(principal: newLoan, annualRate: i.newRate, payment: currentPI)
            let totalPaid = Double(months) * currentPI
            let currentTotal = currentPI * Double(monthsRemaining)
            keepPayment = .init(
                monthsToPayoff: months,
                monthsEarly: monthsRemaining - months,
                totalSavings: currentTotal - totalPaid - effectiveCosts,
                payoffDate: calendar.date(byAdding: .month, value: months, to: .now) ?? .now
            )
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
            effectiveClosingCosts: effectiveCosts,
            breakEvenMonths: breakEvenMonths,
            staySavings: staySavings,
            payoffShiftYears: i.newTermYears - monthsRemaining / 12,
            cumulative: cumulative,
            targetRate: targetRate,
            keepPayment: keepPayment
        )
    }

    /// The current loan's remaining principal when derived from original terms.
    /// (Balance, months remaining) — the view uses this for display too.
    static func derivedCurrentLoan(inputs i: RefinanceInputs) -> (balance: Double, monthsRemaining: Int) {
        let originalMonths = max(1, i.originalTermYears * 12)
        let elapsed = min(Int(i.yearsSinceStart * 12), originalMonths - 12)
        return (
            remainingBalance(
                principal: i.originalLoanAmount,
                annualRate: i.currentRate,
                totalMonths: originalMonths,
                elapsedMonths: elapsed
            ),
            originalMonths - elapsed
        )
    }

    /// Fully-amortizing fixed-rate payment.
    static func payment(principal: Double, annualRate: Double, months: Int) -> Double {
        let monthlyRate = annualRate / 100 / 12
        if monthlyRate < 1e-9 { return principal / Double(months) }
        let factor = pow(1 + monthlyRate, Double(months))
        return principal * monthlyRate * factor / (factor - 1)
    }

    /// Principal left after `elapsedMonths` of a fully-amortizing loan.
    private static func remainingBalance(principal: Double, annualRate: Double,
                                         totalMonths n: Int, elapsedMonths m: Int) -> Double {
        let r = annualRate / 100 / 12
        if r < 1e-9 { return principal * Double(n - m) / Double(n) }
        let factor = pow(1 + r, Double(n))
        return principal * (factor - pow(1 + r, Double(m))) / (factor - 1)
    }

    /// Months to retire `principal` paying `payment` per month — closed form,
    /// matching MortgageEngine's convention (final partial payment counts a month).
    private static func monthsToPayoff(principal: Double, annualRate: Double, payment: Double) -> Int {
        let r = annualRate / 100 / 12
        if r < 1e-9 { return Int(ceil(principal / payment)) }
        guard payment > principal * r else { return .max } // payment doesn't cover interest
        let n = -log(1 - principal * r / payment) / log(1 + r)
        return Int(ceil(n))
    }

    /// Binary search for the highest new rate where `netSavings` (as a function
    /// of the new monthly payment) stays positive.
    private static func solveTargetRate(
        balance: Double, months: Int,
        netSavings: (Double) -> Double
    ) -> Double? {
        // If even a 0% offer doesn't net savings, no target exists.
        if netSavings(payment(principal: balance, annualRate: 0, months: months)) <= 0 {
            return nil
        }
        var lo = 0.0, hi = 25.0
        for _ in 0..<40 {
            let mid = (lo + hi) / 2
            if netSavings(payment(principal: balance, annualRate: mid, months: months)) > 0 {
                lo = mid
            } else {
                hi = mid
            }
        }
        return (lo * 8).rounded(.down) / 8 // snap down to eighths — the stated threshold must still win
    }
}
