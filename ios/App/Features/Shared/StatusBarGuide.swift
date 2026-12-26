import SwiftUI

/// Whether the clock and the battery at the top stand on a photograph. The shell is our own, so no navigation stack decides
/// the status bar for the app; the overlay window (`CelebrationWindowInstaller`) reads this and draws them in white.
@MainActor @Observable
final class StatusBarGuide {
    static let shared = StatusBarGuide()

    /// The page shown last has the say.
    private var pages: [(id: UUID, isOnPhoto: Bool)] = []
    var isOnPhoto: Bool { pages.last?.isOnPhoto ?? false }

    func set(_ isOnPhoto: Bool, for id: UUID) {
        if let index = pages.firstIndex(where: { $0.id == id }) {
            if pages[index].isOnPhoto != isOnPhoto { pages[index].isOnPhoto = isOnPhoto }
        } else {
            pages.append((id, isOnPhoto))
        }
    }

    func remove(_ id: UUID) {
        if pages.contains(where: { $0.id == id }) { pages.removeAll { $0.id == id } }
    }
}

extension EnvironmentValues {
    /// False in a tab that is kept alive behind the selected one.
    @Entry var isTabSelected = true
}

extension View {
    /// Status bar and toolbar in white while a photograph lies behind them.
    func barsOnPhoto(_ isOn: Bool) -> some View { modifier(BarsOnPhoto(isOn: isOn)) }

    /// No edge effect at the top of this scroll view while its photograph lies there.
    func photoScroll() -> some View { modifier(PhotoScroll()) }
}

private struct PhotoUnderBars: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// On the scroll view that holds a `barsOnPhoto` page. With "Reduce Transparency" on, the system's edge effect is an opaque
/// strip in the page's colour, which would cover the top of the photograph and the white clock on it.
private struct PhotoScroll: ViewModifier {
    @State private var isOnPhoto = false

    func body(content: Content) -> some View {
        content
            .scrollEdgeEffectHidden(isOnPhoto, for: .top)
            .onPreferenceChange(PhotoUnderBars.self) { isOnPhoto = $0 }
    }
}

private struct BarsOnPhoto: ViewModifier {
    let isOn: Bool
    @Environment(\.isTabSelected) private var isTabSelected
    @Environment(\.colorScheme) private var colorScheme
    @State private var id = UUID()
    @State private var isShown = false

    /// Nil while the page is not on the screen. In the dark appearance the bar is white anyway.
    private var wish: Bool? { isShown && isTabSelected ? isOn && colorScheme == .light : nil }

    func body(content: Content) -> some View {
        content
            .toolbarColorScheme(isOn ? .dark : nil, for: .navigationBar)
            .preference(key: PhotoUnderBars.self, value: isOn)
            .onAppear { isShown = true }
            .onDisappear { isShown = false; StatusBarGuide.shared.remove(id) }
            .onChange(of: wish, initial: true) { _, wish in
                if let wish { StatusBarGuide.shared.set(wish, for: id) } else { StatusBarGuide.shared.remove(id) }
            }
    }
}
