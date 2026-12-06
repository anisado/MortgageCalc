//
//  Theme.swift
//  MortgageCalc
//
//  Dark, premium visual language for the whole app.
//

import SwiftUI

enum Theme {
    // Adaptive palette — follows the system appearance.
    static let background = Color(light: 0xF3F4F6, dark: 0x0C0F13)
    static let card = Color(light: 0xFFFFFF, dark: 0x13181F)
    static let cardElevated = Color(light: 0xFFFFFF, dark: 0x161C25) // hero cards — one step above
    static let cardBorder = Color(lightOpacity: 0.10, darkOpacity: 0.06)
    static let chipFill = Color(lightOpacity: 0.06, darkOpacity: 0.05)   // unselected chips/pills
    static let accent = Color(light: 0x0B8F5F, dark: 0x3DDC97)           // money green
    static let accentSecondary = Color(light: 0x1D7FA8, dark: 0x2BB7F0)  // cool blue
    static let text = Color(light: 0x1A1A2E, dark: 0xFFFFFF)
    static let textSecondary = Color(lightHex: 0x5A5A72, darkWhiteOpacity: 0.55)
    static let danger = Color(light: 0xC74B4B, dark: 0xFF6B6B)
    static let gold = Color(light: 0xB98A1B, dark: 0xF5C869)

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

    /// Adaptive color — one hex value per interface style.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }

    /// Adaptive text tone — a light-mode hex, or white at a given opacity in dark mode.
    init(lightHex: UInt32, darkWhiteOpacity: Double) {
        self.init(uiColor: UIColor { traits in
            if traits.userInterfaceStyle == .dark {
                return UIColor.white.withAlphaComponent(darkWhiteOpacity)
            }
            return UIColor(
                red: CGFloat((lightHex >> 16) & 0xFF) / 255,
                green: CGFloat((lightHex >> 8) & 0xFF) / 255,
                blue: CGFloat(lightHex & 0xFF) / 255,
                alpha: 1
            )
        })
    }

    /// Adaptive neutral fill — black at `lightOpacity` in light mode,
    /// white at `darkOpacity` in dark mode.
    init(lightOpacity: Double, darkOpacity: Double) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.white.withAlphaComponent(darkOpacity)
                : UIColor.black.withAlphaComponent(lightOpacity)
        })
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
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct CardTitle: View {
    let title: String
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
                    .foregroundStyle(Theme.textSecondary)
            }
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
        }
    }
}

// MARK: - Budget warning banner

/// Shared "over your budget" warning used across tabs when the purchase
/// price exceeds the affordability estimate.
struct BudgetWarningBanner: View {
    let detail: String
    var actionTitle: String? = nil
    var onAction: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.danger)
            VStack(alignment: .leading, spacing: 4) {
                Text("Over your budget")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let actionTitle, let onAction {
                    Button(actionTitle, action: onAction)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.danger)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.danger.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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
                    .foregroundStyle(Theme.text)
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