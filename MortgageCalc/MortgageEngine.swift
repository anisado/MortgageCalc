//
//  MortgageEngine.swift
//  MortgageCalc
//
//  Pure math for mortgage payments, costs, and amortization.
//

import Foundation

// MARK: - Inputs

struct MortgageInputs {
    var homePrice: Double = 450_000
    var downPaymentPercent: Double = 20        // percent of home price
    var interestRate: Double = 6.5             // annual percent
    var loanTermYears: Int = 30
    var propertyTaxRate: Double = 1.1          // percent of home price, per year
    var annualInsurance: Double = 2_000        // dollars per year
    var monthlyHOA: Double = 0                 // dollars per month
    /// Annual PMI rate applied to the loan balance when LTV > 80%.
    /// Real PMI is priced in LTV bands (and by credit score) — these are
    /// mid-range estimates for a borrower with good credit.
    var pmiAnnualRate: Double {
        switch loanToValue {
        case ..<85: return 0.30      // 80–85% LTV
        case ..<90: return 0.45      // 85–90%
        case ..<95: return 0.60      // 90–95%
        default: return 0.75         // 95%+
        }
    }

    var downPaymentAmount: Double { homePrice * downPaymentPercent / 100 }
    var loanAmount: Double { max(0, homePrice - downPaymentAmount) }
    var loanToValue: Double { homePrice > 0 ? loanAmount / homePrice * 100 : 0 }
    var needsPMI: Bool { loanToValue > 80 }
}

// MARK: - One monthly row of the amortization schedule

struct AmortizationRow: Identifiable, Hashable {
    let id: Int               // month number, 1-based
    let principal: Double
    let interest: Double
    let balance: Double       // remaining balance after this payment
}

// MARK: - One year of aggregated schedule data (for chart + table)

struct YearlySummary: Identifiable, Hashable {
    let id: Int               // loan year, 1-based
    let yearLabel: String     // e.g. "Year 5"
    var principalPaid: Double = 0
    var interestPaid: Double = 0
    var endBalance: Double = 0
    /// Remaining balance at the end of the loan year, used for the equity chart.
}

// MARK: - Full result

struct MortgageResult {
    let monthlyPrincipalAndInterest: Double
    let monthlyPropertyTax: Double
    let monthlyInsurance: Double
    let monthlyHOA: Double
    let monthlyPMI: Double
    /// Months PMI is paid — until the balance first reaches 80% of the home price.
    let pmiMonths: Int
    /// When PMI ends (last PMI month); nil if the loan never needs PMI.
    let pmiEndDate: Date?
    let totalMonthly: Double
    let totalInterest: Double
    let totalCostOfLoan: Double       // total principal + interest paid
    let payoffDate: Date
    let schedule: [AmortizationRow]
    let yearly: [YearlySummary]
}

// MARK: - Engine

enum MortgageEngine {

    /// `extraMonthly` is added to principal every month; `lumpSum` is a
    /// one-time principal payment applied at `lumpSumMonth` (1-based).
    static func calculate(
        inputs: MortgageInputs,
        extraMonthly: Double = 0,
        lumpSum: Double = 0,
        lumpSumMonth: Int = .max,
        calendar: Calendar = .current
    ) -> MortgageResult {
        let loan = inputs.loanAmount
        let months = max(1, inputs.loanTermYears * 12)
        let monthlyRate = inputs.interestRate / 100 / 12

        // Standard fixed-rate payment formula. Handles a 0% rate gracefully.
        let pi: Double
        if monthlyRate < 1e-9 {
            pi = loan / Double(months)
        } else {
            let factor = pow(1 + monthlyRate, Double(months))
            pi = loan * monthlyRate * factor / (factor - 1)
        }

        let monthlyTax = inputs.homePrice * inputs.propertyTaxRate / 100 / 12
        let monthlyInsurance = inputs.annualInsurance / 12
        let monthlyHOA = inputs.monthlyHOA
        let monthlyPMI = inputs.needsPMI ? loan * inputs.pmiAnnualRate / 100 / 12 : 0

        let totalMonthly = pi + monthlyTax + monthlyInsurance + monthlyHOA + monthlyPMI

        // Amortization schedule.
        var balance = loan
        var schedule: [AmortizationRow] = []
        schedule.reserveCapacity(months)
        var totalInterest = 0.0
        var month = 0
        let pmiThreshold = inputs.homePrice * 0.8
        var pmiMonths = 0

        while month < months && balance > 0.005 {
            month += 1
            // PMI is billed while the balance exceeds 80% of the home price.
            if inputs.needsPMI && balance > pmiThreshold { pmiMonths += 1 }
            let interestPart = balance * monthlyRate
            var principalPart = pi - interestPart
            principalPart += extraMonthly + (month == lumpSumMonth ? lumpSum : 0)
            // Final payment: pay off whatever is left so we never go negative.
            if principalPart >= balance {
                principalPart = balance
            }
            balance -= principalPart
            totalInterest += interestPart
            schedule.append(AmortizationRow(id: month, principal: principalPart, interest: interestPart, balance: max(0, balance)))
        }

        // Yearly aggregation.
        var yearly: [YearlySummary] = []
        for (index, row) in schedule.enumerated() {
            let yearIndex = index / 12
            if yearly.count <= yearIndex {
                yearly.append(YearlySummary(id: yearIndex + 1, yearLabel: "Year \(yearIndex + 1)"))
            }
            yearly[yearIndex].principalPaid += row.principal
            yearly[yearIndex].interestPaid += row.interest
            yearly[yearIndex].endBalance = row.balance
        }

        let payoffDate = calendar.date(byAdding: .month, value: schedule.count, to: .now) ?? .now
        let pmiEndDate = inputs.needsPMI
            ? calendar.date(byAdding: .month, value: pmiMonths, to: .now)
            : nil

        return MortgageResult(
            monthlyPrincipalAndInterest: pi,
            monthlyPropertyTax: monthlyTax,
            monthlyInsurance: monthlyInsurance,
            monthlyHOA: monthlyHOA,
            monthlyPMI: monthlyPMI,
            pmiMonths: pmiMonths,
            pmiEndDate: pmiEndDate,
            totalMonthly: totalMonthly,
            totalInterest: totalInterest,
            totalCostOfLoan: loan + totalInterest,
            payoffDate: payoffDate,
            schedule: schedule,
            yearly: yearly
        )
    }
}

// MARK: - Formatting helpers

extension Double {
    /// Whole-dollar currency, e.g. "$1,234".
    var asWholeCurrency: String {
        formatted(.currency(code: "USD").precision(.fractionLength(0)))
    }

    /// Currency with cents, e.g. "$1,234.56".
    var asCurrency: String {
        formatted(.currency(code: "USD").precision(.fractionLength(2)))
    }

    /// Percent, e.g. "6.5%".
    var asPercent: String {
        formatted(.number.precision(.fractionLength(2))) + "%"
    }
}