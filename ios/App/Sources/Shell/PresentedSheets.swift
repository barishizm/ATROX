import UIKit

/// A notification or link leads to a page that a sheet would cover. The sheet closes like a swipe would close it: one that
/// cannot be swiped away holds something unsaved and stays.
@MainActor
enum PresentedSheets {
    static func close() async {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let root = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController, root.presentedViewController != nil,
              canClose(above: root) else { return }
        await withCheckedContinuation { done in root.dismiss(animated: true) { done.resume() } }
    }

    static func canClose(above controller: UIViewController) -> Bool {
        var next = controller.presentedViewController
        while let sheet = next {
            if sheet.isModalInPresentation { return false }
            next = sheet.presentedViewController
        }
        return true
    }
}
