//
//  MarketRateService.swift
//  MortgageCalc
//
//  Fetches the latest weekly average 30-year fixed mortgage rate
//  (Freddie Mac's Primary Mortgage Market Survey, PMMS).
//
//  Two sources are tried in order; both are free and need no API key:
//  1. FRED (St. Louis Fed) — stable direct CSV mirror of the PMMS series
//     (MORTGAGE30US), updated weekly.
//  2. Freddie Mac's own PMMS_history.csv download.
//

import Foundation

struct MarketRate {
    let rate: Double      // percent, e.g. 6.42
    let date: Date        // survey week date
}

enum MarketRateService {
    enum ServiceError: Error {
        case noData
        case parseFailed
    }

    private static let sources: [(name: String, url: URL)] = [
        (
            "FRED",
            URL(string: "https://fred.stlouisfed.org/graph/fredgraph.csv?id=MORTGAGE30US")!
        ),
        (
            "Freddie Mac",
            URL(string: "https://www.freddiemac.com/pmms/docs/PMMS_history.csv")!
        ),
    ]

    /// Tries each source in order and returns the most recent weekly rate.
    static func fetchLatest30YearFixed() async throws -> MarketRate {
        var lastError: Error?
        for source in sources {
            do {
                return try await fetch(from: source.url)
            } catch {
                lastError = error
            }
        }
        throw lastError ?? ServiceError.noData
    }

    private static func fetch(from url: URL) async throws -> MarketRate {
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("text/csv", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw ServiceError.noData
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw ServiceError.parseFailed
        }
        return try parseLatestRate(text)
    }

    /// Lenient parser: scans every line for a date (MM/dd/yyyy or yyyy-MM-dd)
    /// followed by a plausible percentage, and keeps the newest dated row.
    /// Handles headers, quotes, missing-value dots, and any column order.
    static func parseLatestRate(_ text: String) throws -> MarketRate {
        let dateFormatters: [DateFormatter] = {
            ["MM/dd/yyyy", "yyyy-MM-dd"].map { format in
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.dateFormat = format
                return formatter
            }
        }()

        var bestDate: Date?
        var bestRate: Double?

        for line in text.split(whereSeparator: \.isNewline) {
            let fields = line
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\" \t")) }

            var dateIdx: Int?
            var parsedDate: Date?
            for (index, field) in fields.enumerated() where dateIdx == nil {
                for formatter in dateFormatters {
                    if let date = formatter.date(from: field) {
                        dateIdx = index
                        parsedDate = date
                        break
                    }
                }
            }
            guard let date = parsedDate else { continue }

            // First numeric field after the date that looks like a mortgage rate.
            // FRED marks unpublished weeks with "." which fails Double init.
            var rate: Double?
            for field in fields.dropFirst(dateIdx! + 1) {
                let cleaned = field.replacingOccurrences(of: "%", with: "")
                guard let value = Double(cleaned), (0.01...30).contains(value) else { continue }
                rate = value
                break
            }
            guard let rate else { continue }

            if let bestDate, date <= bestDate { continue }
            bestDate = date
            bestRate = rate
        }

        guard let date = bestDate, let rate = bestRate else {
            throw ServiceError.parseFailed
        }
        return MarketRate(rate: rate, date: date)
    }
}