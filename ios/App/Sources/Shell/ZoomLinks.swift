import DesignSystem
import SwiftUI

/// Pages that grow out of the card that was tapped and go back into it. The cards on screen are written down here, so a page
/// opened from elsewhere (a menu, a deep link) slides in as usual instead of growing out of nowhere.
@MainActor
final class ZoomLinks {
    /// With the photograph on each card, and which card it is: two pages may show the same day, and the one that leaves must
    /// not take the entry of the one that came.
    fileprivate var shown: [AnyHashable: (card: UUID, art: TrainingArt)] = [:]

    fileprivate func left(_ id: AnyHashable, card: UUID) {
        if shown[id]?.card == card { shown[id] = nil }
    }
}

struct ZoomContext {
    let namespace: Namespace.ID
    let links: ZoomLinks
}

extension EnvironmentValues {
    @Entry var zoom: ZoomContext?
    /// The photograph on the card this page grew out of; it stands on the page until the page has loaded.
    @Entry var openingArt: TrainingArt?
}

extension View {
    /// The card a page opens from.
    func zoomSource(_ route: some Hashable, art: TrainingArt, radius: CGFloat = Radius.xl) -> some View {
        modifier(ZoomSource(id: AnyHashable(route), art: art, radius: radius))
    }

    /// The page it opens.
    @ViewBuilder
    func zoomDestination(_ route: some Hashable, in zoom: ZoomContext?) -> some View {
        if let zoom { ZoomPage(id: AnyHashable(route), zoom: zoom) { self } } else { self }
    }
}

private struct ZoomSource: ViewModifier {
    let id: AnyHashable
    let art: TrainingArt
    let radius: CGFloat
    @Environment(\.zoom) private var zoom
    @State private var card = UUID()

    func body(content: Content) -> some View {
        if let zoom {
            content
                .matchedTransitionSource(id: id, in: zoom.namespace) { $0.clipShape(.rect(cornerRadius: radius, style: .continuous)) }
                .onAppear { zoom.links.shown[id] = (card, art) }
                .onDisappear { zoom.links.left(id, card: card) }
        } else {
            content
        }
    }
}

private struct ZoomPage<Page: View>: View {
    let id: AnyHashable
    let zoom: ZoomContext
    let page: Page
    /// Decided once, when the page opens: its card is gone from the screen a moment later.
    @State private var art: TrainingArt?

    init(id: AnyHashable, zoom: ZoomContext, @ViewBuilder page: () -> Page) {
        self.id = id
        self.zoom = zoom
        self.page = page()
        _art = State(initialValue: zoom.links.shown[id]?.art)
    }

    var body: some View {
        if let art {
            page.environment(\.openingArt, art).navigationTransition(.zoom(sourceID: id, in: zoom.namespace))
        } else {
            page
        }
    }
}

/// What a page shows while it loads: the photograph it grew out of, or the usual spinner.
struct OpeningState: View {
    var height: CGFloat = 340
    @Environment(\.openingArt) private var art

    var body: some View {
        if let art {
            VStack(spacing: 0) {
                HeroPicture(art: art, height: height)
                Spacer(minLength: 0)
            }
            .ignoresSafeArea()
            .accessibilityLabel(Text("common.loading"))
        } else {
            LoadingState()
        }
    }
}
