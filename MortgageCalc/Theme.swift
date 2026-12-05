//
//  Theme.swift
//  MortgageCalc
//
//  Dark, premium visual language for the whole app.
//

import SwiftUI

enum Theme {
    // Colors
    static let background = Color(hex: 0x0A0E14)
    static let card = Color(hex: 0x141A24)
    static let cardBorder = Color.white.opacity(0.07)
    static let accent = Color(hex: 0x3DDC97)          // money green
    static let accentSecondary = Color(hex: 0x2BB7F0) // cool blue
    static let textSecondary = Color.white.opacity(0.55)
    static let danger = Color(hex: 0xFF6B6B)
    static let gold = Color(hex: 0xF5C869)

    // Gradients
    static let accentGradient = LinearGradient(
        colors: [accent, accentSecondary],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let heroGradient = LinearGradient(
        colors: [Color(hex: 0x16281F), Color(hex: 0x122030)],
        startPoint: .topLeading,
        endPoint: .bottom
    )

    // Component colors for the payment breakdown (order matches BreakdownView).
    static let breakdownColors: [Color] = [
        accent,          // principal & interest
        accentSecondary, // property tax
        gold,            // insurance
        Color(hex: 0xB58CF2), // HOA
        danger,          // PMI
    ]
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

// MARK: - Reusable card

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content
        }
        .padding(padding)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Theme.cardBorder, lineWidth: 1)
        )
    }
}

struct CardTitle: View {
    let title: String
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
                    .foregroundStyle(Theme.accent)
            }
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
        }
    }
}

// MARK: - Slider row

struct SliderRow: View {
    let title: String
    let symbol: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let displayValue: String
    var tint: Color = Theme.accent

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Label(title, systemImage: symbol)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                Spacer()
                Text(displayValue)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(tint)
                    .contentTransition(.numericText())
            }
            Slider(value: $value, in: range, step: step)
                .tint(tint)
        }
    }
}