//
//  ShareSheet.swift
//  MortgageCalc
//
//  System share sheet wrapper — lets the user email, message,
//  or save the generated report.
//

import SwiftUI

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    /// Called once an activity (mail, message, save, AirDrop…) finishes successfully.
    var onCompleted: () -> Void = {}

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in
            if completed { onCompleted() }
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
