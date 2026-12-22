import SwiftUI
import UIKit

/// The system's share sheet for something that has to be made first; `ShareLink` needs it ready before the tap.
struct ActivitySheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// A file made for sharing.
struct WorkoutFile: Identifiable {
    let url: URL
    let id = UUID()
}
