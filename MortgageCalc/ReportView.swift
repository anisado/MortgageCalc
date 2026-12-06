//
//  ReportView.swift
//  MortgageCalc
//
//  Print-friendly report pages rendered to PDF for sharing.
//  Light ink-on-white styling so it reads well printed or in email.
//  Each analysis mode gets its own labeled section.
//

import SwiftUI

private enum Ink {
    static let text = Color(hex: 0x1A1A2E)
    static let secondary = Color(hex: 0x5A5A72)
    static let border = Color.black.opacity(0.08)
    static let accent = Color(hex: 0x0B8F5F)
    static let accentSecondary = Color(hex: 0x1D7FA8)
    static let gold = Color(hex: 0xB98A1B)
    static let danger = Color(hex: 0xC74B4B)
    static let purple = Color(hex: 0x7A5BC7)
    static let pink = Color(hex: 0xC74B9E)
}

/// US Letter at 72pt.
let reportPageSize = CGSize(width: 612, height: 792)

// MARK: - Shared page shell (label header + footer)

private struct ReportPage<Content: View>: View {
    let section: String
    let title: String
    let page: Int
    let totalPages: Int
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(section.uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(1.5)
                        .foregroundStyle(Ink.accent)
                    Spacer()
                    Text("PayMyMortgage · \(Date.now.formatted(.dateTime.month(.abbreviated).day().year()))")
                        .font(.system(size: 9))
                        .foregroundStyle(Ink.secondary)
                }
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Ink.text)
            }
            .padding(.bottom, 18)

            Divider().overlay(Ink.border).padding(.bottom, 18)

            content

            Spacer()

            HStack {
                Text("Estimates only — not financial, tax, or lending advice.")
                    .font(.system(size: 8))
                    .foregroundStyle(Ink.secondary)
                Spacer()
                Text("Page \(page) of \(totalPages)")
                    .font(.system(size: 8))
                    .foregroundStyle(Ink.secondary)
            }
        }
        .padding(40)
        .frame(width: reportPageSize.width, height: reportPageSize.height)
        .background(Color.white)
    }
}

// MARK: - Shared row helpers

private struct FactGrid: View {
    let facts: [(String, String)]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
            ForEach(facts, id: \.0) { title, value in
                VStack(spacing: 3) {
                    Text(title)
                        .font(.system(size: 9))
                        .foregroundStyle(Ink.secondary)
                    Text(value)
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Ink.text)
                }
            }
        }
    }
}

private struct CompareRow: View {
    let label: String
    let left: String
    let right: String
    var isHeader = false
    var rightTint: Color = Ink.text

    var body: some View {
        HStack {
            Text(label)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(left)
                .frame(width: 130, alignment: .trailing)
            Text(right)
                .frame(width: 130, alignment: .trailing)
                .foregroundStyle(isHeader ? Ink.secondary : rightTint)
        }
        .font(isHeader ? .system(size: 10, weight: .semibold) : .system(size: 11, weight: .medium))
        .foregroundStyle(isHeader ? Ink.secondary : Ink.text)
        .monospacedDigit()
        .padding(.vertical, 4)
    }
}

private func sectionLabel(_ text: String) -> some View {
    Text(text.uppercased())
        .font(.system(size: 10, weight: .semibold))
        .tracking(1)
        .foregroundStyle(Ink.secondary)
        .padding(.bottom, 10)
}

// MARK: - Lightweight ink-styled charts (print-friendly, no dark theme)

/// Y-axis range rounded out to "nice" tick values (1 / 2 / 2.5 / 5 × 10ⁿ).
/// Always includes zero so areas are drawn from a true baseline.
private struct AxisScale {
    let lo: Double
    let hi: Double
    let ticks: [Double]

    init(_ values: [Double], targetTicks: Int = 4) {
        let minValue = min(0, values.min() ?? 0)
        let maxValue = max(values.max() ?? 0, minValue + 100)
        let raw = (maxValue - minValue) / Double(targetTicks)
        let magnitude = pow(10, floor(log10(raw)))
        let step = [1, 2, 2.5, 5, 10].map { $0 * magnitude }.first { $0 >= raw } ?? raw
        lo = (minValue / step).rounded(.down) * step
        hi = (maxValue / step).rounded(.up) * step
        ticks = Array(stride(from: lo, through: hi + step / 2, by: step))
    }
}

/// A label on the x-axis at a 0–1 fraction of the plot width.
private struct AxisLabel: Identifiable {
    var id: String { text }
    let fraction: Double
    let text: String
}

/// Short axis currency: "$350K", "$1.25M", "-$6K".
private func compactCurrency(_ value: Double) -> String {
    let sign = value < 0 ? "-" : ""
    let amount = abs(value)
    let trim: (Double) -> String = { $0.formatted(.number.precision(.fractionLength(0...2))) }
    if amount >= 1_000_000 { return "\(sign)$\(trim(amount / 1_000_000))M" }
    if amount >= 1_000 { return "\(sign)$\(trim(amount / 1_000))K" }
    return "\(sign)$\(trim(amount))"
}

/// Year labels for a time axis. `firstYear` is the year at the left edge
/// (0 = today, 1 = the first loan year) and `lastYear` the one at the right.
private func yearLabels(firstYear: Int, lastYear: Int) -> [AxisLabel] {
    let span = lastYear - firstYear
    guard span > 0 else { return [] }
    let step = span <= 10 ? 2 : (span <= 30 ? 5 : 10)
    var years = [firstYear]
    years += stride(from: step, through: lastYear, by: step).filter { $0 - firstYear >= max(2, step / 2) }
    return years.map { year in
        AxisLabel(
            fraction: Double(year - firstYear) / Double(span),
            text: year == 0 ? "Now" : "Yr \(year)"
        )
    }
}

/// Wraps a plot with a labeled y-axis (gridlines + dollar ticks) and x-axis labels.
private struct ChartFrame<Plot: View>: View {
    let scale: AxisScale
    let xLabels: [AxisLabel]
    @ViewBuilder var plot: Plot

    var body: some View {
        GeometryReader { geo in
            let gutter: CGFloat = 40, top: CGFloat = 5, footer: CGFloat = 14
            let w = geo.size.width - gutter
            let h = geo.size.height - top - footer
            ZStack(alignment: .topLeading) {
                ForEach(scale.ticks, id: \.self) { tick in
                    let y = top + h * CGFloat(1 - (tick - scale.lo) / (scale.hi - scale.lo))
                    Path { p in
                        p.move(to: CGPoint(x: gutter, y: y))
                        p.addLine(to: CGPoint(x: gutter + w, y: y))
                    }
                    .stroke(Ink.secondary.opacity(tick == 0 ? 0.55 : 0.18), lineWidth: tick == 0 ? 0.8 : 0.5)
                    Text(compactCurrency(tick))
                        .font(.system(size: 7))
                        .monospacedDigit()
                        .foregroundStyle(Ink.secondary)
                        .frame(width: gutter - 6, alignment: .trailing)
                        .position(x: (gutter - 6) / 2, y: y)
                }
                ForEach(xLabels) { label in
                    let x = gutter + w * CGFloat(label.fraction)
                    Path { p in
                        p.move(to: CGPoint(x: x, y: top + h))
                        p.addLine(to: CGPoint(x: x, y: top + h + 3))
                    }
                    .stroke(Ink.secondary.opacity(0.55), lineWidth: 0.8)
                    Text(label.text)
                        .font(.system(size: 7))
                        .monospacedDigit()
                        .foregroundStyle(Ink.secondary)
                        .fixedSize()
                        .position(x: x, y: top + h + 9)
                }
                plot
                    .frame(width: w, height: h)
                    .offset(x: gutter, y: top)
            }
        }
    }
}

/// One plotted line (optionally filled underneath). `xs` are x positions as
/// 0–1 fractions so series with different spans share a common time axis.
private struct ChartSeries {
    let color: Color
    let fill: Bool
    let values: [Double]
    var xs: [Double]? = nil
}

/// Multi-series line/area chart drawn against a shared y-axis scale.
private struct SeriesChart: View {
    let series: [ChartSeries]
    let scale: AxisScale
    /// Dashed vertical marker at this x-fraction, with a dot on series[0].
    var markerFraction: Double? = nil
    /// Caption drawn beside the marker dot.
    var markerLabel: String? = nil

    var body: some View {
        GeometryReader { geo in
            let lo = scale.lo
            let range = scale.hi - scale.lo
            let w = geo.size.width, h = geo.size.height
            let point: (ChartSeries, Int) -> CGPoint = { s, i in
                let n = s.values.count
                let xf = s.xs?[i] ?? Double(i) / Double(max(n - 1, 1))
                return CGPoint(
                    x: w * CGFloat(xf),
                    y: h * CGFloat(1 - (s.values[i] - lo) / range)
                )
            }
            ZStack {
                ForEach(Array(series.enumerated()), id: \.offset) { _, s in
                    let n = s.values.count
                    if s.fill {
                        Path { p in
                            guard n > 1 else { return }
                            let base = h * CGFloat(1 - (max(lo, 0) - lo) / range)
                            p.move(to: CGPoint(x: w * CGFloat(s.xs?.first ?? 0), y: base))
                            for i in 0..<n { p.addLine(to: point(s, i)) }
                            p.addLine(to: CGPoint(x: w * CGFloat(s.xs?.last ?? 1), y: base))
                            p.closeSubpath()
                        }
                        .fill(s.color.opacity(0.15))
                    }
                    Path { p in
                        guard n > 1 else { return }
                        p.move(to: point(s, 0))
                        for i in 1..<n { p.addLine(to: point(s, i)) }
                    }
                    .stroke(s.color, lineWidth: 2)
                }
                if let f = markerFraction, let first = series.first, first.values.count > 1 {
                    let x = w * f
                    Path { p in
                        p.move(to: CGPoint(x: x, y: 0))
                        p.addLine(to: CGPoint(x: x, y: h))
                    }
                    .stroke(Ink.secondary, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    let idx = f * Double(first.values.count - 1)
                    let i0 = Int(idx.rounded(.down))
                    let i1 = min(i0 + 1, first.values.count - 1)
                    let t = idx - Double(i0)
                    let v = first.values[i0] + (first.values[i1] - first.values[i0]) * t
                    let y = h * CGFloat(1 - (v - lo) / range)
                    Circle()
                        .fill(Ink.text)
                        .frame(width: 7, height: 7)
                        .position(x: x, y: y)
                    if let markerLabel {
                        // Zero-width frame: the text hangs off the marker without
                        // needing its measured width. Up-left or down-right keeps
                        // it clear of a rising line.
                        let onLeft = f > 0.2
                        Text(markerLabel)
                            .font(.system(size: 8, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Ink.text)
                            .fixedSize()
                            .frame(width: 0, alignment: onLeft ? .trailing : .leading)
                            .position(x: x + (onLeft ? -7 : 7), y: min(h - 6, max(6, y + (onLeft ? -9 : 9))))
                    }
                }
            }
        }
    }
}

/// Two stacked area layers: `bottom` from the axis, `top` stacked on it.
private struct StackedArea: View {
    let bottom: [Double]
    let top: [Double]
    let bottomColor: Color
    let topColor: Color
    let scale: AxisScale

    var body: some View {
        GeometryReader { geo in
            let n = min(bottom.count, top.count)
            let hi = scale.hi
            let w = geo.size.width, h = geo.size.height
            let pt: (Int, Double) -> CGPoint = { i, v in
                CGPoint(
                    x: w * CGFloat(i) / CGFloat(max(n - 1, 1)),
                    y: h * CGFloat(1 - v / hi)
                )
            }
            ZStack {
                Path { p in
                    guard n > 1 else { return }
                    p.move(to: CGPoint(x: 0, y: h))
                    for i in 0..<n { p.addLine(to: pt(i, bottom[i])) }
                    p.addLine(to: CGPoint(x: w, y: h))
                    p.closeSubpath()
                }
                .fill(bottomColor.opacity(0.75))
                Path { p in
                    guard n > 1 else { return }
                    p.move(to: pt(0, bottom[0]))
                    for i in 0..<n { p.addLine(to: pt(i, bottom[i] + top[i])) }
                    for i in stride(from: n - 1, through: 0, by: -1) { p.addLine(to: pt(i, bottom[i])) }
                    p.closeSubpath()
                }
                .fill(topColor.opacity(0.75))
            }
        }
    }
}

/// Chart with a section-style title, legend dots, and a soft card background.
private struct ChartBlock<Content: View>: View {
    let title: String
    var legend: [(String, Color)] = []
    var height: CGFloat = 130
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .tracking(1)
                .foregroundStyle(Ink.secondary)
            content.frame(height: height)
            if !legend.isEmpty {
                HStack(spacing: 14) {
                    ForEach(legend, id: \.0) { name, color in
                        HStack(spacing: 4) {
                            Circle().fill(color).frame(width: 6, height: 6)
                            Text(name).font(.system(size: 9)).foregroundStyle(Ink.secondary)
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Color(hex: 0xF5F6F8))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Page 1: Payment analysis

struct ReportSummaryPage: View {
    let inputs: MortgageInputs
    let result: MortgageResult
    let page: Int
    let totalPages: Int

    private struct Row: Identifiable {
        var id: String { name }
        let name: String
        let amount: Double
        let color: Color
    }

    private var components: [Row] {
        var list = [
            Row(name: "Principal & Interest", amount: result.monthlyPrincipalAndInterest, color: Ink.accent),
            Row(name: "Property Tax", amount: result.monthlyPropertyTax, color: Ink.accentSecondary),
            Row(name: "Home Insurance", amount: result.monthlyInsurance, color: Ink.gold),
        ]
        if result.monthlyHOA > 0 {
            list.append(Row(name: "HOA Dues", amount: result.monthlyHOA, color: Ink.purple))
        }
        if result.monthlyPMI > 0 {
            list.append(Row(name: "PMI", amount: result.monthlyPMI, color: Ink.pink))
        }
        return list
    }

    var body: some View {
        ReportPage(section: "Section 1 · Payment", title: "Mortgage Payment Analysis", page: page, totalPages: totalPages) {
            VStack(spacing: 4) {
                Text("ESTIMATED MONTHLY PAYMENT")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.5)
                    .foregroundStyle(Ink.secondary)
                Text(result.totalMonthly.asCurrency)
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Ink.accent)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 20)

            FactGrid(facts: [
                ("Home Price", inputs.homePrice.asWholeCurrency),
                ("Down Payment", "\(inputs.downPaymentPercent.formatted(.number.precision(.fractionLength(1))))% · \(inputs.downPaymentAmount.asWholeCurrency)"),
                ("Loan Amount", inputs.loanAmount.asWholeCurrency),
                ("Interest Rate", inputs.interestRate.asPercent),
                ("Term", "\(inputs.loanTermYears) years"),
                ("Paid Off", result.payoffDate.formatted(.dateTime.month(.abbreviated).year())),
            ])
            .padding(.bottom, 18)

            sectionLabel("Monthly Breakdown")
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(components) { c in
                        Rectangle()
                            .fill(c.color)
                            .frame(width: max(0, geo.size.width * c.amount / result.totalMonthly))
                    }
                }
            }
            .frame(height: 10)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .padding(.bottom, 12)

            ForEach(components) { c in
                HStack {
                    Circle().fill(c.color).frame(width: 7, height: 7)
                    Text(c.name).foregroundStyle(Ink.text)
                    Spacer()
                    Text(c.amount.asCurrency)
                        .monospacedDigit()
                        .foregroundStyle(Ink.text)
                    Text("\(c.amount / result.totalMonthly * 100, specifier: "%.0f")%")
                        .font(.system(size: 10))
                        .foregroundStyle(Ink.secondary)
                        .frame(width: 34, alignment: .trailing)
                }
                .font(.system(size: 12))
                .padding(.vertical, 4)
            }

            Divider().overlay(Ink.border).padding(.vertical, 14)

            sectionLabel("Over the Life of the Loan")
            lifetimeRow("Total Interest Paid", result.totalInterest.asCurrency)
            lifetimeRow("Principal + Interest", result.totalCostOfLoan.asWholeCurrency)
            lifetimeRow("Interest as % of Loan",
                        (result.totalInterest / max(1, inputs.loanAmount) * 100)
                            .formatted(.number.precision(.fractionLength(1))) + "%")
            if result.monthlyPMI > 0, let pmiEnd = result.pmiEndDate {
                lifetimeRow("PMI until (~20% equity)",
                            pmiEnd.formatted(.dateTime.month(.abbreviated).year()))
            }

            ChartBlock(
                title: "Principal vs Interest paid each year",
                legend: [("Interest", Ink.gold), ("Principal", Ink.accent)],
                height: 120
            ) {
                let scale = AxisScale(result.yearly.map { $0.interestPaid + $0.principalPaid })
                ChartFrame(scale: scale, xLabels: yearLabels(firstYear: 1, lastYear: result.yearly.count)) {
                    StackedArea(
                        bottom: result.yearly.map(\.interestPaid),
                        top: result.yearly.map(\.principalPaid),
                        bottomColor: Ink.gold,
                        topColor: Ink.accent,
                        scale: scale
                    )
                }
            }
            .padding(.top, 12)
        }
    }

    private func lifetimeRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(Ink.secondary)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(Ink.text)
        }
        .font(.system(size: 12))
        .padding(.vertical, 4)
    }
}

// MARK: - Page 2: Payment details (lifetime cost, equity, term comparison)

struct ReportPaymentDetailPage: View {
    let inputs: MortgageInputs
    let result: MortgageResult
    let page: Int
    let totalPages: Int

    private struct Row: Identifiable {
        var id: String { name }
        let name: String
        let amount: Double
        let color: Color
    }

    /// Where every dollar goes across the whole loan term.
    private var lifetime: [Row] {
        let months = Double(inputs.loanTermYears * 12)
        return [
            Row(name: "Principal", amount: inputs.loanAmount, color: Ink.accent),
            Row(name: "Interest", amount: result.totalInterest, color: Ink.danger),
            Row(name: "Property Tax", amount: result.monthlyPropertyTax * months, color: Ink.accentSecondary),
            Row(name: "Home Insurance", amount: result.monthlyInsurance * months, color: Ink.gold),
            Row(name: "HOA Dues", amount: result.monthlyHOA * months, color: Ink.purple),
            Row(name: "PMI", amount: result.monthlyPMI * Double(result.pmiMonths), color: Ink.pink),
        ].filter { $0.amount > 0 }
    }

    private struct TermRow: Identifiable {
        let id: Int                    // years
        let monthly: Double
        let totalInterest: Double
    }

    private var terms: [TermRow] {
        [15, 20, 30].map { years in
            var i = inputs
            i.loanTermYears = years
            let r = MortgageEngine.calculate(inputs: i)
            return TermRow(id: years, monthly: r.totalMonthly, totalInterest: r.totalInterest)
        }
    }

    var body: some View {
        ReportPage(section: "Section 1 · Payment (continued)", title: "Lifetime Cost, Equity & Loan Terms", page: page, totalPages: totalPages) {
            let lifetimeTotal = max(1, lifetime.reduce(0) { $0 + $1.amount })

            sectionLabel("Total cost over \(inputs.loanTermYears) years — \(lifetimeTotal.asWholeCurrency)")
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(lifetime) { row in
                        Rectangle()
                            .fill(row.color)
                            .frame(width: max(0, geo.size.width * row.amount / lifetimeTotal))
                    }
                }
            }
            .frame(height: 10)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .padding(.bottom, 10)

            ForEach(lifetime) { row in
                HStack {
                    Circle().fill(row.color).frame(width: 7, height: 7)
                    Text(row.name).foregroundStyle(Ink.text)
                    Spacer()
                    Text(row.amount.asWholeCurrency)
                        .monospacedDigit()
                        .foregroundStyle(Ink.text)
                    Text("\(row.amount / lifetimeTotal * 100, specifier: "%.0f")%")
                        .font(.system(size: 10))
                        .foregroundStyle(Ink.secondary)
                        .frame(width: 34, alignment: .trailing)
                }
                .font(.system(size: 11))
                .padding(.vertical, 3)
            }

            ChartBlock(
                title: "Loan balance & home equity over time",
                legend: [("Equity", Ink.accent), ("Loan balance", Ink.danger)],
                height: 150
            ) {
                let balance = [inputs.loanAmount] + result.yearly.map(\.endBalance)
                let equity = balance.map { inputs.homePrice - $0 }
                let scale = AxisScale(balance + equity)
                ChartFrame(scale: scale, xLabels: yearLabels(firstYear: 0, lastYear: result.yearly.count)) {
                    SeriesChart(series: [
                        ChartSeries(color: Ink.danger, fill: true, values: balance),
                        ChartSeries(color: Ink.accent, fill: false, values: equity),
                    ], scale: scale)
                }
            }
            .padding(.top, 14)

            if result.yearly.count > 2 {
                let midYear = result.yearly.count / 2
                Text("By year \(midYear), home equity reaches \((inputs.homePrice - result.yearly[midYear - 1].endBalance).asWholeCurrency) (assuming the home's value stays at the purchase price).")
                    .font(.system(size: 10))
                    .foregroundStyle(Ink.secondary)
                    .padding(.top, 8)
            }

            Divider().overlay(Ink.border).padding(.vertical, 14)

            sectionLabel("Compare loan terms")
            termTable
        }
    }

    private var termTable: some View {
        let rows = terms
        let longest = rows.last
        let maxInterest = max(1, rows.map(\.totalInterest).max() ?? 1)
        return VStack(spacing: 0) {
            termRow(term: "Term", monthly: "Monthly payment", interest: "Total interest", saved: "Saved vs 30 yr", bar: nil, isHeader: true)
            Divider().overlay(Ink.border)
            ForEach(rows) { row in
                let isSelected = row.id == inputs.loanTermYears
                termRow(
                    term: "\(row.id) yr\(isSelected ? "  ◂ selected" : "")",
                    monthly: row.monthly.asWholeCurrency,
                    interest: row.totalInterest.asWholeCurrency,
                    saved: row.id == longest?.id ? "—" : ((longest?.totalInterest ?? 0) - row.totalInterest).asWholeCurrency,
                    bar: row.totalInterest / maxInterest,
                    highlight: isSelected
                )
                if row.id != rows.last?.id {
                    Divider().overlay(Ink.border)
                }
            }
            if let selected = rows.first(where: { $0.id == inputs.loanTermYears }), let longest, selected.id != longest.id {
                Text("A \(selected.id)-year term costs \((selected.monthly - longest.monthly).asWholeCurrency) more per month than 30 years but saves \((longest.totalInterest - selected.totalInterest).asWholeCurrency) in interest.")
                    .font(.system(size: 10))
                    .foregroundStyle(Ink.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 10)
            }
        }
    }

    /// One table row; `bar` draws the interest as a share of the costliest term.
    private func termRow(term: String, monthly: String, interest: String, saved: String,
                         bar: Double?, isHeader: Bool = false, highlight: Bool = false) -> some View {
        HStack(spacing: 10) {
            Text(term)
                .foregroundStyle(isHeader ? Ink.secondary : (highlight ? Ink.accent : Ink.text))
                .frame(width: 96, alignment: .leading)
            Text(monthly)
                .frame(width: 96, alignment: .trailing)
            GeometryReader { geo in
                if let bar {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Ink.danger.opacity(highlight ? 0.85 : 0.4))
                        .frame(width: max(3, geo.size.width * bar), height: 6)
                        .frame(maxHeight: .infinity, alignment: .center)
                }
            }
            .frame(height: 12)
            Text(interest)
                .frame(width: 84, alignment: .trailing)
            Text(saved)
                .foregroundStyle(isHeader ? Ink.secondary : Ink.accent)
                .frame(width: 84, alignment: .trailing)
        }
        .font(isHeader ? .system(size: 9, weight: .semibold) : .system(size: 11, weight: highlight ? .semibold : .medium))
        .foregroundStyle(isHeader ? Ink.secondary : Ink.text)
        .monospacedDigit()
        .padding(.vertical, 6)
    }
}

// MARK: - Page 3: Affordability

struct ReportAffordabilityPage: View {
    let inputs: AffordabilityInputs
    let loan: MortgageInputs
    let result: AffordabilityResult
    let page: Int
    let totalPages: Int

    private static let minSalary = 25_000.0
    private static let maxSalary = 500_000.0

    /// Max affordable price across a salary sweep — the affordability curve.
    private var curve: [Double] {
        (0...15).map { i in
            var a = inputs
            a.annualIncome = Self.minSalary + Double(i) * (Self.maxSalary - Self.minSalary) / 15
            return AffordabilityEngine.calculate(affordability: a, loan: loan).maxHomePrice
        }
    }

    private var salaryLabels: [AxisLabel] {
        [Self.minSalary, 100_000, 200_000, 300_000, 400_000, Self.maxSalary].map { salary in
            AxisLabel(
                fraction: (salary - Self.minSalary) / (Self.maxSalary - Self.minSalary),
                text: compactCurrency(salary)
            )
        }
    }

    private var salaryFraction: Double {
        min(1, max(0, (inputs.annualIncome - Self.minSalary) / (Self.maxSalary - Self.minSalary)))
    }

    private var limitText: String {
        switch result.limitingFactor {
        case .housingCap: return "capped by the \(Int(inputs.guideline.frontEndLimit * 100))% housing limit"
        case .totalDebtCap: return "capped by total-debt (back-end) limit"
        case .noRoom: return "debts exceed the debt-to-income cap"
        }
    }

    var body: some View {
        ReportPage(section: "Section 2 · Affordability", title: "How Much Home You Can Afford", page: page, totalPages: totalPages) {
            VStack(spacing: 4) {
                Text("MAX AFFORDABLE PRICE")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.5)
                    .foregroundStyle(Ink.secondary)
                Text(result.maxHomePrice > 0 ? result.maxHomePrice.asWholeCurrency : "—")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Ink.accentSecondary)
                Text(limitText)
                    .font(.system(size: 10))
                    .foregroundStyle(Ink.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 20)

            FactGrid(facts: [
                ("Annual Salary", inputs.annualIncome.asWholeCurrency),
                ("Monthly Debts", inputs.monthlyDebts.asWholeCurrency),
                ("Down Saved", inputs.downPaymentSaved.asWholeCurrency),
                ("Guideline", "\(inputs.guideline.rawValue) \(inputs.guideline.ratioLabel)"),
                ("Insurance", "\(inputs.insuranceRate.formatted(.number.precision(.fractionLength(2))))% / yr"),
                ("Loan", result.mortgageInputsAtMax.loanAmount.asWholeCurrency),
            ])
            .padding(.bottom, 18)

            sectionLabel("Debt-to-Income at Max Price")
            FactGrid(facts: [
                ("Housing", "\(result.frontEndDTI.formatted(.number.precision(.fractionLength(1))))% of \(Int(inputs.guideline.frontEndLimit * 100))%"),
                ("Housing + Debts", "\(result.backEndDTI.formatted(.number.precision(.fractionLength(1))))% of \(Int(inputs.guideline.backEndLimit * 100))%"),
                ("Monthly Housing", result.monthlyHousingAtMax.asWholeCurrency),
            ])
            .padding(.bottom, 14)

            if result.mortgageInputsAtMax.needsPMI {
                note("This price needs PMI — a bigger down payment removes it.")
            }

            ChartBlock(
                title: "Max home price by annual salary — marker shows yours",
                legend: [("Max price", Ink.accentSecondary)],
                height: 210
            ) {
                let values = curve
                let scale = AxisScale(values)
                ChartFrame(scale: scale, xLabels: salaryLabels) {
                    SeriesChart(
                        series: [ChartSeries(color: Ink.accentSecondary, fill: true, values: values)],
                        scale: scale,
                        markerFraction: salaryFraction,
                        markerLabel: "Yours: \(result.maxHomePrice.asWholeCurrency)"
                    )
                }
            }
            .padding(.top, 14)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundStyle(Ink.secondary)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Ink.gold.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - Page 4: Refinance

struct ReportRefinancePage: View {
    let inputs: RefinanceInputs
    let result: RefinanceResult
    let page: Int
    let totalPages: Int

    /// Mirrors the in-app verdict badge — explicit yes/no, not just numbers.
    private var refiVerdict: String {
        switch result.verdict {
        case .worthIt:
            return "Worth it"
        case .worthItWithCatch:
            return result.lifetimeSavings < 0
                ? "Worth it — but the term reset costs interest"
                : "Worth it — if the higher payment fits"
        case .onlyIfYouStay:
            return "Only if you keep it past \(result.breakEvenMonths ?? 0) months"
        case .notWorthIt:
            return "Not worth it"
        }
    }

    private var refiVerdictColor: Color {
        switch result.verdict {
        case .worthIt: return Ink.accent
        case .worthItWithCatch, .onlyIfYouStay: return Ink.gold
        case .notWorthIt: return Ink.danger
        }
    }

    var body: some View {
        ReportPage(section: "Section 3 · Refinance", title: "Refinance Analysis", page: page, totalPages: totalPages) {
            VStack(spacing: 4) {
                Text(result.monthlySavings >= 0 ? "MONTHLY SAVINGS" : "MONTHLY INCREASE")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.5)
                    .foregroundStyle(Ink.secondary)
                Text(abs(result.monthlySavings).asCurrency)
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(result.monthlySavings >= 0 ? Ink.accent : Ink.danger)
                Text("VERDICT: \(refiVerdict.uppercased())")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundStyle(refiVerdictColor)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 12)

            CompareRow(label: "", left: "Current", right: "New", isHeader: true)
            Divider().overlay(Ink.border)
            CompareRow(label: "Rate", left: inputs.currentRate.asPercent, right: inputs.newRate.asPercent)
            CompareRow(label: "Payment", left: "\(result.currentPI.asWholeCurrency)/mo", right: "\(result.newPI.asWholeCurrency)/mo")
            CompareRow(label: "Loan", left: result.currentBalance.asWholeCurrency, right: result.newLoanAmount.asWholeCurrency)
            CompareRow(label: "Interest left", left: result.currentRemainingInterest.asWholeCurrency, right: result.newTotalInterest.asWholeCurrency, rightTint: result.lifetimeSavings >= 0 ? Ink.accent : Ink.danger)
            CompareRow(label: "Paid off", left: payoffYear(result.monthsRemaining), right: payoffYear(inputs.newTermYears * 12))

            Divider().overlay(Ink.border).padding(.vertical, 10)

            sectionLabel("Break-Even & Savings")
            FactGrid(facts: [
                ("Closing costs", result.effectiveClosingCosts.asWholeCurrency),
                ("Break-even", result.breakEvenMonths.map { "\($0) mo" } ?? "Never"),
                ("Net in \(Int(inputs.yearsKeeping)) yr", result.staySavings.asWholeCurrency),
                ("Lifetime impact", result.lifetimeSavings.asWholeCurrency),
                ("Costs rolled in?", inputs.rollCostsIntoLoan ? "Yes" : "No"),
                ("Payoff shift", result.payoffShiftYears > 0 ? "+\(result.payoffShiftYears) yr" : "None"),
            ])
            .padding(.bottom, 14)

            if let target = result.targetRate {
                note("A new rate below \(target.asPercent) beats the current loan within \(Int(inputs.yearsKeeping)) years.")
                    .padding(.bottom, 8)
            }
            if let keep = result.keepPayment {
                note("Keep paying the current \(result.currentPI.asWholeCurrency)/mo on the new loan → paid off \(keep.payoffDate.formatted(.dateTime.month(.abbreviated).year())), saving \(keep.totalSavings.asWholeCurrency) total.")
                    .padding(.bottom, 8)
            }

            if result.cumulative.count > 1 {
                ChartBlock(
                    title: "Net position vs keeping the current loan — crosses zero at break-even",
                    legend: [("Interest saved − closing costs", Ink.accent)],
                    height: 108
                ) {
                    let sampled = cumulativePoints
                    let scale = AxisScale(sampled.map { $0.saved })
                    let years = (result.cumulative.last?.id ?? 0) / 12
                    ChartFrame(scale: scale, xLabels: yearLabels(firstYear: 0, lastYear: years)) {
                        SeriesChart(
                            series: [ChartSeries(color: Ink.accent, fill: true,
                                                 values: sampled.map { $0.saved },
                                                 xs: sampled.map { $0.fraction })],
                            scale: scale,
                            markerFraction: breakEvenFraction,
                            markerLabel: result.breakEvenMonths.map { "Break-even: \($0) mo" }
                        )
                    }
                }
                .padding(.top, 14)
            }
        }
    }

    /// Downsampled cumulative-savings curve (~2 points per year) with
    /// x positions as fractions of the full horizon.
    private var cumulativePoints: [(saved: Double, fraction: Double)] {
        let points = result.cumulative
        let lastID = Double(points.last?.id ?? 1)
        let step = max(1, points.count / 60)
        var sampled = stride(from: 0, to: points.count, by: step)
            .map { (saved: points[$0].saved, fraction: Double(points[$0].id) / lastID) }
        if let last = points.last, sampled.last?.saved != last.saved {
            sampled.append((last.saved, 1))
        }
        return sampled
    }

    private var breakEvenFraction: Double? {
        guard let be = result.breakEvenMonths, let last = result.cumulative.last, last.id > 0 else { return nil }
        return min(1, Double(be) / Double(last.id))
    }

    private func payoffYear(_ months: Int) -> String {
        (Calendar.current.date(byAdding: .month, value: months, to: .now) ?? .now)
            .formatted(.dateTime.year())
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundStyle(Ink.secondary)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Ink.gold.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - Page 5: Payoff acceleration

struct ReportPayoffPage: View {
    let inputs: PayoffInputs
    let baseline: MortgageResult
    let result: PayoffResult
    let page: Int
    let totalPages: Int

    var body: some View {
        ReportPage(section: "Section 4 · Payoff", title: "Early Payoff Acceleration", page: page, totalPages: totalPages) {
            if inputs.hasExtras {
                VStack(spacing: 4) {
                    Text("INTEREST SAVED")
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(1.5)
                        .foregroundStyle(Ink.secondary)
                    Text(result.interestSaved.asWholeCurrency)
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Ink.accent)
                    Text("paid off \(result.accelerated.payoffDate.formatted(.dateTime.month(.abbreviated).year())) — \(monthsEarlyLabel) sooner")
                        .font(.system(size: 10))
                        .foregroundStyle(Ink.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 20)

                FactGrid(facts: [
                    ("Extra monthly", inputs.extraMonthly.asWholeCurrency),
                    ("Biweekly plan", inputs.biweekly ? "On" : "Off"),
                    ("Lump sum", inputs.lumpSum > 0 ? "\(inputs.lumpSum.asWholeCurrency) yr \(inputs.lumpSumYear)" : "None"),
                ])
                .padding(.bottom, 18)

                CompareRow(label: "", left: "Standard", right: "Extras", isHeader: true)
                Divider().overlay(Ink.border)
                CompareRow(label: "Payoff", left: baseline.payoffDate.formatted(.dateTime.month(.abbreviated).year()), right: result.accelerated.payoffDate.formatted(.dateTime.month(.abbreviated).year()), rightTint: Ink.accent)
                CompareRow(label: "Interest", left: baseline.totalInterest.asWholeCurrency, right: result.accelerated.totalInterest.asWholeCurrency, rightTint: Ink.accent)
                CompareRow(label: "Months", left: "\(baseline.schedule.count)", right: "\(result.accelerated.schedule.count)", rightTint: Ink.accent)

                if let basePMI = result.pmiFreeMonthBaseline, let accelPMI = result.pmiFreeMonthAccelerated {
                    CompareRow(label: "PMI until", left: pmiDate(basePMI), right: pmiDate(accelPMI), rightTint: Ink.accent)
                    if result.pmiSaved > 0 {
                        note("Reaching 20% equity sooner saves another \(result.pmiSaved.asWholeCurrency) in PMI.")
                            .padding(.top, 10)
                    }
                }

                ChartBlock(
                    title: "Loan balance over time",
                    legend: [("Standard", Ink.secondary), ("With extras", Ink.accent)],
                    height: 200
                ) {
                    let maxYear = Double(max(baseline.yearly.count, 1))
                    let standard = result.balancePoints.filter { $0.series == "Standard" }
                    let extras = result.balancePoints.filter { $0.series == "With extras" }
                    let scale = AxisScale(result.balancePoints.map(\.value))
                    ChartFrame(scale: scale, xLabels: yearLabels(firstYear: 0, lastYear: baseline.yearly.count)) {
                        SeriesChart(series: [
                            ChartSeries(color: Ink.secondary, fill: false,
                                        values: standard.map(\.value),
                                        xs: standard.map { Double($0.year) / maxYear }),
                            ChartSeries(color: Ink.accent, fill: true,
                                        values: extras.map(\.value),
                                        xs: extras.map { Double($0.year) / maxYear }),
                        ], scale: scale)
                    }
                }
                .padding(.top, 12)
            } else {
                VStack(spacing: 8) {
                    Text("No extra payments configured.")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Ink.text)
                    Text("Open the Payoff tab in the app and add an extra monthly payment, biweekly plan, or lump sum to see how much faster the loan could be paid off.")
                        .font(.system(size: 11))
                        .foregroundStyle(Ink.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            }
        }
    }

    private var monthsEarlyLabel: String {
        let years = result.monthsEarly / 12
        let months = result.monthsEarly % 12
        if years == 0 { return "\(months) mo" }
        if months == 0 { return "\(years) yr" }
        return "\(years) yr \(months) mo"
    }

    private func pmiDate(_ month: Int) -> String {
        (Calendar.current.date(byAdding: .month, value: month, to: .now) ?? .now)
            .formatted(.dateTime.month(.abbreviated).year())
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundStyle(Ink.secondary)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Ink.accent.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - Page 6: yearly schedule

struct ReportSchedulePage: View {
    let result: MortgageResult
    let page: Int
    let totalPages: Int

    /// Balance chart at top, then the yearly table split into two columns
    /// so all years fit on a single page.
    var body: some View {
        ReportPage(section: "Section 5 · Schedule", title: "Yearly Amortization", page: page, totalPages: totalPages) {
            ChartBlock(
                title: "Remaining loan balance",
                legend: [("Balance", Ink.accentSecondary)],
                height: 170
            ) {
                // Start from the opening balance so the axis runs from today.
                let opening = result.yearly.first.map { $0.endBalance + $0.principalPaid }
                let values = (opening.map { [$0] } ?? []) + result.yearly.map(\.endBalance)
                let scale = AxisScale(values)
                ChartFrame(scale: scale, xLabels: yearLabels(firstYear: 0, lastYear: result.yearly.count)) {
                    SeriesChart(series: [
                        ChartSeries(color: Ink.accentSecondary, fill: true, values: values)
                    ], scale: scale)
                }
            }
            .padding(.bottom, 14)

            let half = (result.yearly.count + 1) / 2
            HStack(alignment: .top, spacing: 18) {
                scheduleTable(Array(result.yearly.prefix(half)))
                scheduleTable(Array(result.yearly.dropFirst(half)))
            }
        }
    }

    private func scheduleTable(_ years: [YearlySummary]) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text("Yr").frame(width: 24, alignment: .leading)
                Text("Principal").frame(maxWidth: .infinity, alignment: .trailing)
                Text("Interest").frame(maxWidth: .infinity, alignment: .trailing)
                Text("Balance").frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(.system(size: 8, weight: .semibold))
            .foregroundStyle(Ink.secondary)

            Divider().overlay(Ink.border)

            ForEach(years) { y in
                HStack(spacing: 4) {
                    Text("\(y.id)")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Ink.accent)
                        .frame(width: 24, alignment: .leading)
                    Text(y.principalPaid.asWholeCurrency)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    Text(y.interestPaid.asWholeCurrency)
                        .foregroundStyle(Ink.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    Text(y.endBalance.asWholeCurrency)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .font(.system(size: 9))
                .monospacedDigit()
                .foregroundStyle(Ink.text)
                .padding(.vertical, 3.5)
                if y.id != years.last?.id {
                    Divider().overlay(Ink.border)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}
