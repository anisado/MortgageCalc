//
//  ReportExporter.swift
//  MortgageCalc
//
//  Renders the report pages to a multi-page PDF in the temp directory.
//

import SwiftUI

@MainActor
enum ReportExporter {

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
            .appendingPathComponent("PayMyMortgage-Report-\(stamp).pdf")

        var mediaBox = CGRect(origin: .zero, size: reportPageSize)
        guard let consumer = CGDataConsumer(url: url as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            return nil
        }

        let affordability = AffordabilityEngine.calculate(affordability: affordabilityInputs, loan: inputs)
        let refinance = RefinanceEngine.calculate(inputs: refinanceInputs)
        let payoff = PayoffEngine.calculate(loan: inputs, payoff: payoffInputs, baseline: result)

        let totalPages = 5
        let pages: [AnyView] = [
            AnyView(ReportSummaryPage(inputs: inputs, result: result, page: 1, totalPages: totalPages)),
            AnyView(ReportAffordabilityPage(inputs: affordabilityInputs, loan: inputs, result: affordability, page: 2, totalPages: totalPages)),
            AnyView(ReportRefinancePage(inputs: refinanceInputs, result: refinance, page: 3, totalPages: totalPages)),
            AnyView(ReportPayoffPage(inputs: payoffInputs, baseline: result, result: payoff, page: 4, totalPages: totalPages)),
            AnyView(ReportSchedulePage(result: result, page: 5, totalPages: totalPages)),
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
