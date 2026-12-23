import DesignSystem
import SwiftUI

extension View {
    /// Draws a chart from its first day to today when it is first seen, and again for another `series`.
    func chartDrawsIn(_ series: some Hashable) -> some View { modifier(ChartReveal(series: AnyHashable(series))) }
}

private struct ChartReveal: ViewModifier {
    let series: AnyHashable
    @State private var shown = 0.0
    @State private var isSeen = false

    func body(content: Content) -> some View {
        content
            .chartPlotStyle { plot in
                plot.mask(alignment: .leading) {
                    // Wider than the plot: a tag over the first or last point is not cut.
                    GeometryReader { proxy in
                        Rectangle().frame(width: (proxy.size.width + 80) * shown, height: proxy.size.height + 160).offset(x: -40, y: -80)
                    }
                }
            }
            .onScrollVisibilityChange(threshold: 0.3) { isVisible in
                guard isVisible, !isSeen else { return }
                isSeen = true
                draw()
            }
            .onChange(of: series) { if isSeen { draw() } }
    }

    private func draw() {
        shown = 0
        withMotion(DSMotion.draw) { shown = 1 }
    }
}
