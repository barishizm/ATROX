#if DEBUG
import UIKit

/// `-debug-tap a,b,c` presses the elements with these accessibility identifiers one after the other once the screen asked for with
/// `-debug-open` stands, so that `tools/autopilot/shots.sh` reaches sheets and dialogs without a test run. A name ending in `*`
/// takes the first element that starts with it; `label:Text` goes by the label; `#2` at the end takes the third match;
/// `scroll:1` moves the page a screenful down first, for what is not built before it is seen.
@MainActor
enum DebugTaps {
    static let steps: [String] = (UserDefaults.standard.string(forKey: "debug-tap") ?? "").split(separator: ",").map(String.init)

    static func run() async {
        guard !steps.isEmpty else { return }
        turnOnElements()
        for step in steps {
            if step.hasPrefix("scroll:") {
                try? await Task.sleep(for: .seconds(2))
                DebugScreens.scrollDown(Double(step.dropFirst(7)) ?? 1)
                continue
            }
            var targets: [NSObject] = []
            for _ in 0..<24 where targets.isEmpty {
                try? await Task.sleep(for: .milliseconds(350))
                targets = find(step)
            }
            if targets.isEmpty { print("DEBUG-TAP missing \(step)"); return }
            // A cell can carry the identifier of what it holds and answer nothing.
            let pressed = targets.contains { $0.accessibilityActivate() }
            if !pressed, let control = targets.lazy.compactMap({ $0 as? UIControl }).first { control.sendActions(for: .touchUpInside) }
            print("DEBUG-TAP \(step) \(pressed) \(targets.map { String(describing: type(of: $0)) })")
            try? await Task.sleep(for: .milliseconds(900))
        }
    }

    /// SwiftUI builds its accessibility elements only when something reads them; UI tests switch this on the same way.
    private static func turnOnElements() {
        let root = ProcessInfo.processInfo.environment["IPHONE_SIMULATOR_ROOT"] ?? ""
        guard let library = dlopen(root + "/usr/lib/libAccessibility.dylib", RTLD_NOW), let symbol = dlsym(library, "_AXSSetAutomationEnabled") else { return }
        unsafeBitCast(symbol, to: (@convention(c) (Int32) -> Void).self)(1)
    }

    private static func find(_ step: String) -> [NSObject] {
        let parts = step.split(separator: "#", maxSplits: 1).map(String.init)
        let index = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
        var found: [NSObject] = []
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).filter { !$0.isHidden }
        for window in windows.reversed() { collect(window, name: parts[0], into: &found, depth: 0) }
        return Array(found.dropFirst(index))
    }

    private static func collect(_ element: NSObject, name: String, into found: inout [NSObject], depth: Int) {
        guard depth < 80 else { return }
        if let view = element as? UIView, view.isHidden || view.alpha < 0.01 { return }
        if matches(element, name), !found.contains(element) { found.append(element) }
        var children: [NSObject] = (element.accessibilityElements ?? []).compactMap { $0 as? NSObject }
        if children.isEmpty {
            let count = element.accessibilityElementCount()
            if count != NSNotFound, count > 0 { children = (0..<count).compactMap { element.accessibilityElement(at: $0) as? NSObject } }
        }
        if let view = element as? UIView { children += view.subviews as [NSObject] }
        for child in children { collect(child, name: name, into: &found, depth: depth + 1) }
    }

    private static func matches(_ element: NSObject, _ name: String) -> Bool {
        if name.hasPrefix("label:") { return element.accessibilityLabel == String(name.dropFirst(6)) }
        guard let id = (element as? UIAccessibilityIdentification)?.accessibilityIdentifier ?? element.value(forKey: "accessibilityIdentifier") as? String
        else { return false }
        return name.hasSuffix("*") ? id.hasPrefix(name.dropLast()) : id == name
    }
}
#endif
