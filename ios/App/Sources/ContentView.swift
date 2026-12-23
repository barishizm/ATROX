import DesignSystem
import SwiftUI

struct ContentView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var systemLocale
    let reopenStore: @MainActor () -> Void

    var body: some View {
        Group {
            if container.storeFailed { StoreUnavailableView(retry: reopenStore) } else { RootView() }
        }
        #if DEBUG
        .modifier(DebugWindow())
        #endif
            .environment(\.locale, container.language.effectiveLocale(system: systemLocale))
            .dsRootTheme(container.appearance.preference)
    }
}
