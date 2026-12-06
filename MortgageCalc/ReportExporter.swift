//
//  ReportExporter.swift
//  MortgageCalc
//
//  Renders the report pages to a multi-page PDF in the temp directory.
//

import SwiftUI

@MainActor
enum ReportExporter {

    private static let filePrefix = "PayMyMortgage-Report-"

    /// Deletes reports left in the temp directory by an earlier session —
    /// e.g. when the app was killed while the share sheet was open.
    static func removeLeftoverReports() {
        let directory = FileManager.default.temporaryDirectory
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix(filePrefix) && file.pathExtension == "pdf" {
            try? FileManager.default.removeItem(at: file)
        }
    }

    static func generate(
        inputs: MortgageInputs,
        result: MortgageResult,
        affordabilityInputs: AffordabilityInputs,
        refinanceInputs: RefinanceInputs,
        payoffInputs: PayoffInputs
    ) -> URL? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let stamp = formatter.string(from: .now)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(filePrefix)\(stamp).pdf")

        var mediaBox = CGRect(origin: .zero, size: reportPageSize)
        guard let consumer = CGDataConsumer(url: url as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            return nil
        }

        let affordability = AffordabilityEngine.calculate(affordability: affordabilityInputs, loan: inputs)
        let refinance = RefinanceEngine.calculate(inputs: refinanceInputs)
        let payoff = PayoffEngine.calculate(loan: inputs, payoff: payoffInputs, baseline: result)

        let totalPages = 6
        let pages: [AnyView] = [
            AnyView(ReportSummaryPage(inputs: inputs, result: result, page: 1, totalPages: totalPages)),
            AnyView(ReportPaymentDetailPage(inputs: inputs, result: result, page: 2, totalPages: totalPages)),
            AnyView(ReportAffordabilityPage(inputs: affordabilityInputs, loan: inputs, result: affordability, page: 3, totalPages: totalPages)),
            AnyView(ReportRefinancePage(inputs: refinanceInputs, result: refinance, page: 4, totalPages: totalPages)),
            AnyView(ReportPayoffPage(inputs: payoffInputs, baseline: result, result: payoff, page: 5, totalPages: totalPages)),
            AnyView(ReportSchedulePage(result: result, page: 6, totalPages: totalPages)),
        ]

        for page in pages {
            let renderer = ImageRenderer(content: page)
            renderer.scale = 3 // crisp text in the rasterized PDF
            context.beginPDFPage(nil)
            renderer.render { _, render in render(context) }
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }
}
