//
//  MarketRateRow.swift
//  MortgageCalc
//
//  Reusable row: fetch and apply the latest weekly 30-year
//  fixed average from Freddie Mac's Mortgage Market Survey.
//

import SwiftUI

struct MarketRateRow: View {
    let marketRate: MarketRate?
    let isFetching: Bool
    let error: String?
    let onFetch: () -> Void
    /// Called with the fetched rate when the user taps "Use It".
    let onUse: (Double) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Label("Market Rate", systemImage: "waveform.path.ecg")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.text)
                Spacer()

                if isFetching {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Button(action: onFetch) {
                        Text(marketRate == nil ? "Fetch Latest" : "Refresh")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Theme.accent.opacity(0.14))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isFetching)
                }
            }

            if let marketRate {
                HStack(spacing: 8) {
                    Text("30-yr fixed avg: \(marketRate.rate.formatted(.number.precision(.fractionLength(2))))%  ·  wk of \(marketRate.date.formatted(.dateTime.month().day().year()))")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Button {
                        withAnimation(.snappy) {
                            onUse((marketRate.rate * 8).rounded() / 8)
                        }
                    } label: {
                        Text("Use It")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.background)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Theme.accent)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            } else if let error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Theme.danger)
            } else {
                Text("Weekly US average from Freddie Mac's Mortgage Market Survey.")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}
