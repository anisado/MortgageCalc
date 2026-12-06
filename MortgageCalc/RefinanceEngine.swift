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

/// An explicit yes/no answer on the refinance offer.
enum RefinanceVerdict {
    /// Ahead at the stay horizon and over the full life of the loan.
    case worthIt
    /// Ahead at the stay horizon, with a trade-off (higher payment, or more
    /// lifetime interest if the new loan is kept to term).
    case worthItWithCatch
    /// Behind at the stay horizon, but comes out ahead if kept longer.
    case onlyIfYouStay
    case notWorthIt
}

struct RefinanceResult {
    let currentBalance: Double           // resolved principal owed today
    let currentPI: Double                // current monthly principal + interest
    let newPI: Double                    // refi monthly principal + interest
    let newLoanAmount: Double            // balance (+ costs if rolled in)
    let monthlySavings: Double           // current - new; negative means it costs more
    let monthsRemaining: Int
    let currentRemainingInterest: Double // interest left to pay on the current loan
    let newTotalInterest: Double         // interest over the whole new loan
    let lifetimeSavings: Double          // currentRemainingInterest - (newInterest + costs)
    /// Dollar cost of the discount points on the new loan amount.
    let pointsCost: Double
    /// Fees + points − lender credit, floored at zero.
    let effectiveClosingCosts: Double
    /// First month the refi is ahead of the current loan — interest saved so
    /// far exceeds the closing costs. nil when it never gets ahead.
    let breakEvenMonths: Int?
    /// Net position after `yearsKeeping`: payments saved − closing costs −
    /// the extra balance still owed (equivalently, interest saved − costs).
    let staySavings: Double
    let verdict: RefinanceVerdict
    /// How many years the payoff date moves out (positive = later payoff).
    let payoffShiftYears: Int
    /// Net position by month (interest saved − costs), for the break-even chart.
    let cumulative: [SavingsPoint]
    /// Highest new rate at which the refi still wins within the stay horizon —
    /// "any offer below this beats your loan." nil when no rate wins.
    let targetRate: Double?
    /// "Keep paying the old payment" scenario: apply the monthly savings to
    /// principal on the new loan. nil when the new payment isn't lower.
    let keepPayment: KeepPaymentResult?

    struct SavingsPoint: Identifiable {
        let id: Int                      // months since closing
        let saved: Double                // net position (can be negative)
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

        // Fixed fees + points on the new loan amount − lender credit. Rolling
        // the costs in grows the loan the points are charged on, so solve
        // newLoan = balance + fees − credit + points% × newLoan.
        let pointsRate = i.pointsPercent / 100
        let rolledLoan = (balance + i.closingCosts - i.lenderCredit) / (1 - pointsRate)
        let pointsBase = i.rollCostsIntoLoan ? max(balance, rolledLoan) : balance
        let pointsCost = pointsBase * pointsRate
        let effectiveCosts = max(0, i.closingCosts + pointsCost - i.lenderCredit)

        let currentPI = payment(principal: balance, annualRate: i.currentRate, months: monthsRemaining)
        let newLoan = balance + (i.rollCostsIntoLoan ? effectiveCosts : 0)
        let newPI = payment(principal: newLoan, annualRate: i.newRate, months: newMonths)
        let monthlySavings = currentPI - newPI

        let currentInterest = currentPI * Double(monthsRemaining) - balance
        let newInterest = newPI * Double(newMonths) - newLoan
        let lifetimeSavings = currentInterest - newInterest - effectiveCosts

        // Net position month by month. Comparing payments alone would credit
        // a term reset for the bigger balance it leaves behind, and keep
        // counting "savings" after the current loan would have been paid off.
        let horizon = max(monthsRemaining, newMonths)
        let currentInterestByMonth = cumulativeInterest(
            principal: balance, annualRate: i.currentRate, payment: currentPI, months: horizon)
        func net(newRate: Double) -> [Double] {
            let pi = payment(principal: newLoan, annualRate: newRate, months: newMonths)
            let newInterestByMonth = cumulativeInterest(
                principal: newLoan, annualRate: newRate, payment: pi, months: horizon)
            return (0...horizon).map { currentInterestByMonth[$0] - newInterestByMonth[$0] - effectiveCosts }
        }
        let netByMonth = net(newRate: i.newRate)

        let breakEvenMonths = (1...horizon).first { netByMonth[$0] > 0.005 }

        let stayMonths = min(max(0, Int(i.yearsKeeping * 12)), horizon)
        let staySavings = netByMonth[stayMonths]

        // Sample the net position every 6 months (plus month 0 and the end).
        var cumulative: [RefinanceResult.SavingsPoint] = []
        for month in stride(from: 0, through: horizon, by: 6) {
            cumulative.append(.init(id: month, saved: netByMonth[month]))
        }
        if horizon % 6 != 0 {
            cumulative.append(.init(id: horizon, saved: netByMonth[horizon]))
        }

        // Highest new rate that still leaves the refi ahead at the stay horizon.
        // Only the horizon month matters here, so skip the month-by-month arrays.
        let targetRate = solveTargetRate { rate in
            let pi = payment(principal: newLoan, annualRate: rate, months: newMonths)
            let newInterestAtStay = interestPaid(
                principal: newLoan, annualRate: rate, payment: pi, through: stayMonths)
            return currentInterestByMonth[stayMonths] - newInterestAtStay - effectiveCosts
        }

        let verdict: RefinanceVerdict
        if staySavings > 0 {
            verdict = (monthlySavings > 0 && lifetimeSavings >= 0) ? .worthIt : .worthItWithCatch
        } else if let breakEvenMonths, breakEvenMonths > stayMonths {
            verdict = .onlyIfYouStay
        } else {
            verdict = .notWorthIt
        }

        // "Keep paying the old payment" scenario — only meaningful when the
        // new required payment is lower, freeing principal each month.
        var keepPayment: RefinanceResult.KeepPaymentResult? = nil
        if monthlySavings > 0 {
            let months = monthsToPayoff(principal: newLoan, annualRate: i.newRate, payment: currentPI)
            // Principal + interest actually paid (the last payment is partial).
            // Rolled-in costs are already inside the new loan's principal.
            let totalPaid = newLoan + interestPaid(
                principal: newLoan, annualRate: i.newRate, payment: currentPI, through: months)
            let currentTotal = currentPI * Double(monthsRemaining)
            let cashCosts = i.rollCostsIntoLoan ? 0 : effectiveCosts
            keepPayment = .init(
                monthsToPayoff: months,
                monthsEarly: monthsRemaining - months,
                totalSavings: currentTotal - totalPaid - cashCosts,
                payoffDate: calendar.date(byAdding: .month, value: months, to: .now) ?? .now
            )
        }

        return RefinanceResult(
            currentBalance: balance,
            currentPI: currentPI,
            newPI: newPI,
            newLoanAmount: newLoan,
            monthlySavings: monthlySavings,
            monthsRemaining: monthsRemaining,
            currentRemainingInterest: currentInterest,
            newTotalInterest: newInterest,
            lifetimeSavings: lifetimeSavings,
            pointsCost: pointsCost,
            effectiveClosingCosts: effectiveCosts,
            breakEvenMonths: breakEvenMonths,
            staySavings: staySavings,
            verdict: verdict,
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

    /// Interest paid through each month (index 0...months) on a loan paying
    /// `payment` per month; stops accruing once the balance is retired.
    private static func cumulativeInterest(principal: Double, annualRate: Double,
                                           payment: Double, months: Int) -> [Double] {
        let r = annualRate / 100 / 12
        var balance = principal
        var paid = 0.0
        var result = [0.0]
        result.reserveCapacity(months + 1)
        for _ in 0..<months {
            if balance > 0.005 {
                let interest = balance * r
                paid += interest
                balance = max(0, balance - (payment - interest))
            }
            result.append(paid)
        }
        return result
    }

    /// Interest paid through `months` on a loan paying `payment` per month.
    private static func interestPaid(principal: Double, annualRate: Double,
                                     payment: Double, through months: Int) -> Double {
        let r = annualRate / 100 / 12
        var balance = principal
        var paid = 0.0
        for _ in 0..<months where balance > 0.005 {
            let interest = balance * r
            paid += interest
            balance = max(0, balance - (payment - interest))
        }
        return paid
    }

    /// Binary search for the highest new rate where `netSavings` (as a function
    /// of the new annual rate) stays positive.
    private static func solveTargetRate(netSavings: (Double) -> Double) -> Double? {
        // If even a 0% offer doesn't net savings, no target exists.
        if netSavings(0) <= 0 {
            return nil
        }
        var lo = 0.0, hi = 25.0
        for _ in 0..<40 {
            let mid = (lo + hi) / 2
            if netSavings(mid) > 0 {
                lo = mid
            } else {
                hi = mid
            }
        }
        let snapped = (lo * 8).rounded(.down) / 8 // snap down to eighths — the stated threshold must still win
        return snapped > 0 ? snapped : nil
    }
}
