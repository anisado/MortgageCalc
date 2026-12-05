//
//  ZipTaxStore.swift
//  MortgageCalc
//
//  Loads the bundled zip database (ZipsDB.json + TaxData.json) and
//  looks up an estimated property tax rate for a US zip code.
//
//  Data notes:
//  - ZipsDB.json covers ~41,500 USPS zips: zip -> [state, city].
//  - TaxData.json holds state-level effective property tax estimates
//    (annual % of home value) plus a small curated sample of zips with
//    nicer display names (e.g. "Venice" instead of "Los Angeles").
//  - County-level rates don't exist as a free dataset; tax estimates
//    are therefore state-level. The zip itself is fully resolved.
//

import Foundation

struct ZipTaxStore {
    // MARK: - Bundled data model

    struct StateTax: Decodable {
        let name: String
        let rate: Double
    }

    struct ZipInfo: Decodable {
        let state: String
        let city: String
    }

    struct TaxData: Decodable {
        let version: Int
        let disclaimer: String
        let states: [String: StateTax]
        let zips: [String: ZipInfo]
    }

    /// Compact full-zip table: zip -> [state, city].
    struct ZipTable: Decodable {
        let version: Int
        let zips: [String: [String]]
    }

    // MARK: - Lookup result

    struct LookupResult {
        let zip: String
        let stateCode: String
        let stateName: String
        let city: String
        let estimatedRate: Double
    }

    // MARK: - Store

    static let shared = ZipTaxStore()

    private let taxData: TaxData?
    private let zipTable: ZipTable?

    private init() {
        if
            let url = Bundle.main.url(forResource: "TaxData", withExtension: "json"),
            let contents = try? Data(contentsOf: url),
            let decoded = try? JSONDecoder().decode(TaxData.self, from: contents)
        {
            taxData = decoded
        } else {
            taxData = nil
        }

        if
            let url = Bundle.main.url(forResource: "ZipsDB", withExtension: "json"),
            let contents = try? Data(contentsOf: url),
            let decoded = try? JSONDecoder().decode(ZipTable.self, from: contents)
        {
            zipTable = decoded
        } else {
            zipTable = nil
        }
    }

    /// Look up a 5-digit zip. Returns nil for malformed zips, or if the
    /// zip isn't in the database / dataset failed to load.
    func lookup(zip: String) -> LookupResult? {
        guard let taxData else { return nil }

        let trimmed = zip.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 5, trimmed.allSatisfy(\.isNumber) else { return nil }

        // Curated sample zips get nicer display names; fall back to the
        // full zip table for the remaining ~41,400 zips.
        let resolved: (stateCode: String, city: String)?
        if let info = taxData.zips[trimmed] {
            resolved = (info.state, info.city)
        } else if let entry = zipTable?.zips[trimmed], entry.count == 2 {
            resolved = (entry[0], entry[1])
        } else {
            resolved = nil
        }

        guard let resolved, let state = taxData.states[resolved.stateCode] else { return nil }

        return LookupResult(
            zip: trimmed,
            stateCode: resolved.stateCode,
            stateName: state.name,
            city: resolved.city,
            estimatedRate: state.rate
        )
    }
}