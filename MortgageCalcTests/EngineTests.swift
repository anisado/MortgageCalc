//
//  EngineTests.swift
//  MortgageCalcTests
//
//  Numeric checks for the calculation engines.
//

import Testing
import Foundation
@testable import MortgageCalc

@MainActor
struct MortgageEngineTests {

    @Test func standardPaymentAndSchedule() {
        let result = MortgageEngine.calculate(inputs: MortgageInputs())
        #expect(abs(result.monthlyPrincipalAndInterest - 2275.44) < 0.01)
        #expect(result.schedule.count == 360)
        #expect(result.schedule.last?.balance == 0)
        #expect(abs(result.totalInterest - 459_160.16) < 1)
    }

    @Test func zeroRateSplitsPrincipalEvenly() {
        var inputs = MortgageInputs()
        inputs.interestRate = 0
        let result = MortgageEngine.calculate(inputs: inputs)
        #expect(abs(result.monthlyPrincipalAndInterest - 1000) < 0.01)
        #expect(result.totalInterest == 0)
    }

    @Test func pmiOnlyBelowTwentyPercentDown() {
        var inputs = MortgageInputs()
        #expect(MortgageEngine.calculate(inputs: inputs).monthlyPMI == 0)
        inputs.downPaymentPercent = 5
        let result = MortgageEngine.calculate(inputs: inputs)
        #expect(abs(result.monthlyPMI - 267.19) < 0.01)
        #expect(result.pmiMonths > 0 && result.pmiMonths < 360)
    }

    @Test func fullCashPurchaseHasNoLoan() {
        var inputs = MortgageInputs()
        inputs.downPaymentPercent = 100
        let result = MortgageEngine.calculate(inputs: inputs)
        #expect(result.monthlyPrincipalAndInterest == 0)
        #expect(result.schedule.isEmpty)
    }
}

@MainActor
struct PayoffEngineTests {

    @Test func extrasShortenTheLoan() {
        let loan = MortgageInputs()
        let base = MortgageEngine.calculate(inputs: loan)
        let result = PayoffEngine.calculate(loan: loan, payoff: PayoffInputs(), baseline: base)
        #expect(result.monthsEarly > 0)
        #expect(result.interestSaved > 0)
    }

    @Test func lumpSumYearBeyondTermIsClampedNotIgnored() {
        var loan = MortgageInputs()
        loan.loanTermYears = 15
        let base = MortgageEngine.calculate(inputs: loan)
        var payoff = PayoffInputs()
        payoff.extraMonthly = 0
        payoff.lumpSum = 50_000
        payoff.lumpSumYear = 20
        let result = PayoffEngine.calculate(loan: loan, payoff: payoff, baseline: base)
        #expect(result.interestSaved > 0)
        #expect(result.monthsEarly > 0)
    }
}

@MainActor
struct AffordabilityEngineTests {

    @Test func maxPriceExactlyFillsTheBudget() {
        var inputs = AffordabilityInputs()
        inputs.annualIncome = 120_000
        let result = AffordabilityEngine.calculate(affordability: inputs, loan: MortgageInputs())
        #expect(abs(result.monthlyHousingBudget - 3600) < 0.01)
        #expect(abs(result.monthlyHousingAtMax - result.monthlyHousingBudget) < 0.01)
        // The payment engine agrees with the affordability engine at that price.
        let payment = MortgageEngine.calculate(inputs: result.mortgageInputsAtMax)
        #expect(abs(payment.totalMonthly - result.monthlyHousingAtMax) < 0.01)
    }

    @Test func debtsOverTheCapLeaveNoRoom() {
        var inputs = AffordabilityInputs()
        inputs.annualIncome = 30_000
        inputs.monthlyDebts = 2_000
        let result = AffordabilityEngine.calculate(affordability: inputs, loan: MortgageInputs())
        #expect(result.maxHomePrice == 0)
        #expect(result.limitingFactor == .noRoom)
    }
}

@MainActor
struct RefinanceEngineTests {

    /// Same rate, longer term: the payment drops but nothing is actually saved.
    @Test func termResetAtSameRateIsNotWorthIt() {
        var inputs = RefinanceInputs()
        inputs.currentRate = 6
        inputs.newRate = 6
        inputs.yearsRemaining = 20
        inputs.closingCosts = 3_000
        let result = RefinanceEngine.calculate(inputs: inputs)
        #expect(result.monthlySavings > 0)
        #expect(result.staySavings < 0)
        #expect(result.breakEvenMonths == nil)
        #expect(result.verdict == .notWorthIt)
        #expect(result.targetRate != nil && result.targetRate! < 6)
    }

    /// Net position must end at the lifetime figure, not keep climbing after
    /// the current loan would have been paid off.
    @Test func netPositionConvergesToLifetimeSavings() {
        var inputs = RefinanceInputs()
        inputs.currentBalance = 200_000
        inputs.currentRate = 7
        inputs.yearsRemaining = 10
        inputs.newRate = 6.5
        inputs.newTermYears = 30
        inputs.yearsKeeping = 30
        let result = RefinanceEngine.calculate(inputs: inputs)
        #expect(abs(result.staySavings - result.lifetimeSavings) < 1)
        #expect(abs((result.cumulative.last?.saved ?? 0) - result.lifetimeSavings) < 1)
        #expect(result.cumulative.first?.saved == -result.effectiveClosingCosts)
        #expect(result.lifetimeSavings < 0)
    }

    @Test func lowerRateSameTermIsWorthIt() throws {
        var inputs = RefinanceInputs()
        inputs.yearsRemaining = 30
        let result = RefinanceEngine.calculate(inputs: inputs)
        #expect(result.verdict == .worthIt)
        #expect(result.staySavings > 0)
        #expect(result.lifetimeSavings > 0)
        // Interest-based break-even lands near costs ÷ first-month interest saved.
        let breakEven = try #require(result.breakEvenMonths)
        #expect((15...19).contains(breakEven))
    }

    @Test func shorterTermWithHigherPaymentIsWorthItWithCatch() {
        var inputs = RefinanceInputs()
        inputs.newTermYears = 15
        let result = RefinanceEngine.calculate(inputs: inputs)
        #expect(result.monthlySavings < 0)
        #expect(result.lifetimeSavings > 0)
        #expect(result.verdict == .worthItWithCatch)
    }

    @Test func derivedModeReportsTheAmortizedBalance() {
        var inputs = RefinanceInputs()
        inputs.deriveFromOriginal = true
        let result = RefinanceEngine.calculate(inputs: inputs)
        #expect(abs(result.currentBalance - 377_515.11) < 0.01)
        #expect(result.monthsRemaining == 300)
    }

    @Test func rolledInPointsAreChargedOnTheNewLoan() {
        var inputs = RefinanceInputs()
        inputs.pointsPercent = 1
        #expect(RefinanceEngine.calculate(inputs: inputs).pointsCost == 3_500)
        inputs.rollCostsIntoLoan = true
        let result = RefinanceEngine.calculate(inputs: inputs)
        #expect(abs(result.pointsCost - result.newLoanAmount * 0.01) < 0.01)
        #expect(abs(result.newLoanAmount - (350_000 + 6_000 + result.pointsCost)) < 0.01)
    }

    /// Paying the old payment on the new loan: closing costs count once,
    /// whether paid in cash or rolled into the balance.
    @Test func keepPaymentSavingsCountCostsOnce() throws {
        var inputs = RefinanceInputs()
        let cash = try #require(RefinanceEngine.calculate(inputs: inputs).keepPayment)
        inputs.rollCostsIntoLoan = true
        let rolled = try #require(RefinanceEngine.calculate(inputs: inputs).keepPayment)
        #expect(cash.totalSavings > rolled.totalSavings)

        // Independent check: pay the old payment on the $356K loan until it's gone.
        let result = RefinanceEngine.calculate(inputs: inputs)
        var balance = result.newLoanAmount
        var totalPaid = 0.0
        while balance > 0.005 {
            let due = balance * (1 + inputs.newRate / 1200)
            let paid = min(result.currentPI, due)
            totalPaid += paid
            balance = due - paid
        }
        let expected = result.currentPI * Double(result.monthsRemaining) - totalPaid
        #expect(abs(rolled.totalSavings - expected) < 1)
    }

    @Test func rolledCostsStartTheNetPositionAtMinusCosts() {
        var inputs = RefinanceInputs()
        inputs.rollCostsIntoLoan = true
        let result = RefinanceEngine.calculate(inputs: inputs)
        #expect(result.newLoanAmount == 356_000)
        #expect(result.cumulative.first?.saved == -6_000)
    }
}
