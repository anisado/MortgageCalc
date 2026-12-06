//
//  ReportExporter.swift
//  MortgageCalc
//
//  Renders the report pages to a multi-page PDF in the temp directory.
//

import SwiftUI

@MainActor
enum ReportExporter {

    static func generate(inputs: MortgageInputs, result: MortgageResult) -> URL? {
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

        let pages: [AnyView] = [
            AnyView(ReportSummaryPage(inputs: inputs, result: result)),
            AnyView(ReportSchedulePage(result: result)),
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
