//
//  MortgageCalcApp.swift
//  MortgageCalc
//
//  Created by AS on 12/5/26.
//

import SwiftUI

@main
struct MortgageCalcApp: App {
    init() {
        ReportExporter.removeLeftoverReports()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
