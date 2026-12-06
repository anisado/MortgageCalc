//
//  SettingsView.swift
//  MortgageCalc
//
//  Preferences sheet: appearance, data reset, and app info.
//

import SwiftUI

enum AppTheme: String, CaseIterable, Identifiable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"
    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var uiUserInterfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Applies the theme at the window level — `.preferredColorScheme` alone can
/// fail to re-apply when the selection changes while a sheet is presented.
func applyInterfaceStyle(_ theme: AppTheme) {
    for scene in UIApplication.shared.connectedScenes {
        guard let windowScene = scene as? UIWindowScene else { continue }
        for window in windowScene.windows {
            window.overrideUserInterfaceStyle = theme.uiUserInterfaceStyle
        }
    }
}

struct SettingsView: View {
    @AppStorage("appTheme") private var appTheme: AppTheme = .system
    @AppStorage("autoFetchRate") private var autoFetchRate = false
    let onResetInputs: () -> Void
    @Environment(\.dismiss) private var dismiss

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Theme", selection: $appTheme) {
                        ForEach(AppTheme.allCases) { theme in
                            Text(theme.rawValue).tag(theme)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Appearance")
                } footer: {
                    Text("System follows your iPhone's Light/Dark setting.")
                }

                Section {
                    Toggle("Fetch on Launch", isOn: $autoFetchRate)
                } header: {
                    Text("Market Rate")
                } footer: {
                    Text("Automatically pulls the latest weekly 30-year fixed average when the app opens. You'll still tap \"Use It\" to apply it.")
                }

                Section {
                    Button(role: .destructive) {
                        onResetInputs()
                        dismiss()
                    } label: {
                        Label("Reset All Inputs", systemImage: "arrow.counterclockwise")
                    }
                } header: {
                    Text("Calculator")
                } footer: {
                    Text("Restores payment, affordability, refinance, and payoff inputs to their defaults.")
                }

                Section {
                    LabeledContent("Version", value: appVersion)
                    Label {
                        Text("All calculations run on your device. Nothing you enter is stored or sent anywhere.")
                            .font(.footnote)
                    } icon: {
                        Image(systemName: "lock.shield")
                            .foregroundStyle(.green)
                    }
                } header: {
                    Text("About")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    SettingsView(onResetInputs: {})
}
