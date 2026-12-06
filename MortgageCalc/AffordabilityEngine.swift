//
//  AffordabilityEngine.swift
//  MortgageCalc
//
//  Works backwards from salary and debts to a maximum home price,
//  using lender-style debt-to-income (DTI) limits.
//

import Foundation

// MARK: - Inputs

struct AffordabilityInputs: Equatable {
    var annualIncome: Double = 95_000        // gross household income, per year
    var monthlyDebts: Double = 350           // car, student loans, credit cards, etc.
    var downPaymentSaved: Double = 60_000    // cash available for the down payment
    var insuranceRate: Double = 0.35         // % of home price, per year
    var guideline: DTIGuideline = .standard
}

// MARK: - Lending guidelines (front-end / back-end DTI caps)

enum DTIGuideline: String, CaseIterable, Identifiable {
    case conservative = "Conservative"
    case standard = "Standard"
    case stretch = "Stretch"

    var id: String { rawValue }

    /// Max share of gross monthly income that may go to housing.
    var frontEndLimit: Double {
        switch self {
        case .conservative: return 0.28
        case .standard: return 0.36
        case .stretch: return 0.43
        }
    }

    /// Max share of gross monthly income for housing plus all other debts.
    var backEndLimit: Double {
        switch self {
        case .conservative: return 0.36
        case .standard: return 0.43
        case .stretch: return 0.50
        }
    }

    /// Short label like "28/36".
    var ratioLabel: String {
        "\(Int(frontEndLimit * 100))/\(Int(backEndLimit * 100))"
    }

    var footnote: String {
        switch self {
        case .conservative:
            return "The classic 28/36 rule — the safest budget."
        case .standard:
            return "Typical conventional-loan qualifying limits."
        case .stretch:
            return "Near the maximum some programs allow with strong credit."
        }
    }
}

// MARK: - Result

enum AffordabilityLimit {
    /// Housing cap (front-end DTI) is what holds the price back.
    case housingCap
    /// The total-debt cap (back-end DTI) is what holds the price back.
    case totalDebtCap
    /// No room in the budget at all — debts alone hit the cap.
    case noRoom
}

struct AffordabilityResult {
    /// Highest home price whose full monthly cost fits the DTI caps.
    let maxHomePrice: Double
    /// The monthly cap housing was solved against.
    let monthlyHousingBudget: Double
    /// Actual monthly housing cost at `maxHomePrice`.
    let monthlyHousingAtMax: Double
    /// Housing ÷ gross monthly income at the max price, as a percent.
    let frontEndDTI: Double
    /// (Housing + other debts) ÷ gross monthly income, as a percent.
    let backEndDTI: Double
    let limitingFactor: AffordabilityLimit
    /// Mortgage inputs at the max price — reuse MortgageEngine for details.
    let mortgageInputsAtMax: MortgageInputs
}

// MARK: - Engine

enum AffordabilityEngine {

    static func calculate(affordability a: AffordabilityInputs, loan l: MortgageInputs) -> AffordabilityResult {
        let grossMonthly = a.annualIncome / 12

        // Housing is bounded by whichever cap bites first:
        //   front-end:  housing <= frontEnd * gross
        //   back-end:   housing + debts <= backEnd * gross
        let frontEndCap = a.guideline.frontEndLimit * grossMonthly
        let backEndCap = a.guideline.backEndLimit * grossMonthly - a.monthlyDebts
        let budget = min(frontEndCap, backEndCap)

        guard budget > 0 else {
            return AffordabilityResult(
                maxHomePrice: 0,
                monthlyHousingBudget: max(0, budget),
                monthlyHousingAtMax: 0,
                frontEndDTI: 0,
                backEndDTI: grossMonthly > 0 ? a.monthlyDebts / grossMonthly * 100 : 0,
                limitingFactor: .noRoom,
                mortgageInputsAtMax: mortgageInputs(price: 0, a: a, l: l)
            )
        }

        // Monthly housing cost grows monotonically with price, so a binary
        // search finds the highest price whose cost fits the budget.
        var lo = 0.0
        var hi = max(30_000_000, a.downPaymentSaved * 2)
        for _ in 0..<80 {
            let mid = (lo + hi) / 2
            if monthlyHousing(price: mid, a: a, l: l) <= budget {
                lo = mid
            } else {
                hi = mid
            }
        }
        let maxPrice = lo
        let housing = monthlyHousing(price: maxPrice, a: a, l: l)

        return AffordabilityResult(
            maxHomePrice: maxPrice,
            monthlyHousingBudget: budget,
            monthlyHousingAtMax: housing,
            frontEndDTI: grossMonthly > 0 ? housing / grossMonthly * 100 : 0,
            backEndDTI: grossMonthly > 0 ? (housing + a.monthlyDebts) / grossMonthly * 100 : 0,
            limitingFactor: frontEndCap <= backEndCap ? .housingCap : .totalDebtCap,
            mortgageInputsAtMax: mortgageInputs(price: maxPrice, a: a, l: l)
        )
    }

    // Full monthly housing cost (P&I + tax + insurance + HOA + PMI) at a price.
    private static func monthlyHousing(price: Double, a: AffordabilityInputs, l: MortgageInputs) -> Double {
        let loan = max(0, price - min(a.downPaymentSaved, price))
        let months = max(1, l.loanTermYears * 12)
        let monthlyRate = l.interestRate / 100 / 12

        let pi: Double
        if monthlyRate < 1e-9 {
            pi = loan / Double(months)
        } else {
            let factor = pow(1 + monthlyRate, Double(months))
            pi = loan * monthlyRate * factor / (factor - 1)
        }

        let tax = price * l.propertyTaxRate / 100 / 12
        let insurance = price * a.insuranceRate / 100 / 12
        let ltv = price > 0 ? loan / price * 100 : 0
        // PMI band from the candidate's own LTV — not the payment inputs',
        // whose band can shift when the affordable price is applied back.
        let pmiBand: Double
        switch ltv {
        case ..<85: pmiBand = 0.30
        case ..<90: pmiBand = 0.45
        case ..<95: pmiBand = 0.60
        default: pmiBand = 0.75
        }
        let pmi = ltv > 80 ? loan * pmiBand / 100 / 12 : 0

        return pi + tax + insurance + l.monthlyHOA + pmi
    }

    private static func mortgageInputs(price: Double, a: AffordabilityInputs, l: MortgageInputs) -> MortgageInputs {
        var inputs = l
        inputs.homePrice = price
        inputs.downPaymentPercent = price > 0 ? min(a.downPaymentSaved, price) / price * 100 : 0
        inputs.annualInsurance = price * a.insuranceRate / 100
        return inputs
    }
}

