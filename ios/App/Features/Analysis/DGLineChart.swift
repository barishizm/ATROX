@preconcurrency import DGCharts
import DesignSystem
import SwiftUI
import UIKit

/// A DGCharts line chart in the Analysis style: a smooth white line over a soft fill with a small ring on every point
/// (marked points in the highlight colour), plus an optional dashed trend, a dashed outlook with its band, and shaded
/// stretches. Touching the chart shows a dashed crosshair and the value on a bubble, and moves `selection` to the
/// nearest point; lifting the finger after a drag clears it.
struct DGLineChart: UIViewRepresentable {
    struct Point: Equatable {
        var date: Date
        var value: Double
        var isMarked = false
    }

    struct Band: Equatable {
        var date: Date
        var mid: Double
        var low: Double
        var high: Double
    }

    struct Content: Equatable {
        var points: [Point]
        var trend: [Point] = []
        var outlook: [Band] = []
        var shaded: [ClosedRange<Date>] = []
        var xDomain: ClosedRange<Date>?
        var locale: Locale = .current
    }

    let content: Content
    @Binding var selection: Date?
    /// The bubble's text for a plotted value.
    var valueText: (Double) -> String = { $0.formatted(.number.precision(.fractionLength(0...1))) }

    func makeCoordinator() -> Coordinator { Coordinator(selection: $selection) }

    func makeUIView(context: Context) -> LineChartView {
        let chart = LineChartView()
        let renderer = ShadedLineRenderer(dataProvider: chart, animator: chart.chartAnimator, viewPortHandler: chart.viewPortHandler)
        chart.renderer = renderer
        context.coordinator.renderer = renderer
        chart.delegate = context.coordinator
        let marker = ValueMarker()
        marker.chartView = chart
        chart.marker = marker
        Self.style(chart)
        return chart
    }

    func updateUIView(_ chart: LineChartView, context: Context) {
        context.coordinator.selection = $selection
        (chart.marker as? ValueMarker)?.text = valueText
        // Rebuilding the data drops the highlight, so only do it when the content itself changed (not on a scrub).
        guard context.coordinator.content != content else { return }
        let hadContent = context.coordinator.content != nil
        context.coordinator.content = content
        Self.load(content, into: chart, renderer: context.coordinator.renderer)
        // A new range or exercise starts without a pick, like the readout above it.
        if hadContent, selection != nil {
            let binding = $selection
            Task { @MainActor in binding.wrappedValue = nil }
        }
    }

    // MARK: Building

    /// Charts work in day units so the x values stay small and readable.
    nonisolated static func x(_ date: Date) -> Double { date.timeIntervalSinceReferenceDate / 86_400 }
    nonisolated static func date(_ x: Double) -> Date { Date(timeIntervalSinceReferenceDate: x * 86_400) }

    private static func style(_ chart: LineChartView) {
        let caption = UIFont.preferredFont(forTextStyle: .caption1)
        chart.backgroundColor = .clear
        chart.noDataText = ""
        chart.legend.enabled = false
        chart.chartDescription.enabled = false
        chart.minOffset = 0
        chart.extraTopOffset = 6
        chart.extraBottomOffset = 2

        chart.scaleXEnabled = false
        chart.scaleYEnabled = false
        chart.pinchZoomEnabled = false
        chart.doubleTapToZoomEnabled = false
        // Horizontal drags scrub; vertical ones are left to the scroll view around the chart.
        chart.dragXEnabled = true
        chart.dragYEnabled = false
        chart.highlightPerDragEnabled = true
        chart.highlightPerTapEnabled = true

        chart.leftAxis.enabled = false
        let yAxis = chart.rightAxis
        yAxis.drawAxisLineEnabled = false
        yAxis.gridColor = UIColor(DSColor.separator)
        yAxis.gridLineWidth = 0.5
        yAxis.labelFont = caption
        yAxis.labelTextColor = UIColor(DSColor.textSecondary)
        yAxis.setLabelCount(4, force: false)
        yAxis.xOffset = 8
        yAxis.valueFormatter = DefaultAxisValueFormatter(decimals: 0)

        let xAxis = chart.xAxis
        xAxis.labelPosition = .bottom
        xAxis.drawGridLinesEnabled = false
        xAxis.drawAxisLineEnabled = false
        xAxis.labelFont = caption
        xAxis.labelTextColor = UIColor(DSColor.textSecondary)
        xAxis.setLabelCount(4, force: false)
        xAxis.granularity = 1
        xAxis.avoidFirstLastClippingEnabled = true
        xAxis.yOffset = 8
    }

    private static func load(_ content: Content, into chart: LineChartView, renderer: ShadedLineRenderer?) {
        let ink = UIColor(DSColor.textPrimary)
        var sets: [LineChartDataSet] = []

        if !content.trend.isEmpty {
            let trend = line(content.trend.map { ChartDataEntry(x: x($0.date), y: $0.value) }, color: UIColor(DSColor.textTertiary), width: 1.5)
            trend.lineDashLengths = [5, 4]
            sets.append(trend)
        }
        if !content.outlook.isEmpty {
            let outlook = line(content.outlook.map { ChartDataEntry(x: x($0.date), y: $0.mid) }, color: ink.withAlphaComponent(0.75), width: 2)
            outlook.lineDashLengths = [2, 4]
            outlook.lineCapType = .round
            sets.append(outlook)
        }

        let sessions = line(content.points.map { ChartDataEntry(x: x($0.date), y: $0.value) }, color: ink, width: 2.5)
        sessions.mode = .horizontalBezier
        sessions.highlightEnabled = true
        sessions.highlightColor = ink.withAlphaComponent(0.7)
        sessions.highlightLineWidth = 1
        sessions.highlightLineDashLengths = [4, 4]
        sessions.drawHorizontalHighlightIndicatorEnabled = true
        sessions.drawVerticalHighlightIndicatorEnabled = true
        sessions.drawCirclesEnabled = true
        sessions.circleRadius = 4
        sessions.circleHoleRadius = 2.4
        sessions.circleHoleColor = UIColor(DSColor.surface)
        sessions.circleColors = content.points.map { $0.isMarked ? UIColor(DSColor.highlight) : ink }
        sessions.drawFilledEnabled = true
        sessions.fillAlpha = 1
        if let gradient = CGGradient(
            colorsSpace: nil, colors: [ink.withAlphaComponent(0).cgColor, ink.withAlphaComponent(0.16).cgColor] as CFArray, locations: [0, 1]
        ) {
            sessions.fill = LinearGradientFill(gradient: gradient, angle: 90)
        }
        sets.append(sessions)

        let values = content.points.map(\.value) + content.trend.map(\.value) + content.outlook.flatMap { [$0.low, $0.high] }
        if let low = values.min(), let high = values.max() {
            let pad = max((high - low) * 0.12, 1)
            chart.rightAxis.axisMinimum = low - pad
            chart.rightAxis.axisMaximum = high + pad
        }
        if let domain = content.xDomain {
            chart.xAxis.axisMinimum = x(domain.lowerBound)
            chart.xAxis.axisMaximum = x(domain.upperBound)
        } else {
            chart.xAxis.resetCustomAxisMin()
            chart.xAxis.resetCustomAxisMax()
        }
        chart.xAxis.valueFormatter = DayAxisFormatter(locale: content.locale)

        renderer?.bands = content.outlook.map { (x($0.date), $0.low, $0.high) }
        renderer?.bandColor = ink.withAlphaComponent(0.12)
        renderer?.shaded = content.shaded.map { (x($0.lowerBound), x($0.upperBound)) }
        renderer?.shadeColor = UIColor(DSColor.warning).withAlphaComponent(0.12)

        chart.data = LineChartData(dataSets: sets)
    }

    private static func line(_ entries: [ChartDataEntry], color: UIColor, width: CGFloat) -> LineChartDataSet {
        let set = LineChartDataSet(entries: entries, label: "")
        set.axisDependency = .right
        set.setColor(color)
        set.lineWidth = width
        set.lineCapType = .round
        set.drawCirclesEnabled = false
        set.drawValuesEnabled = false
        set.highlightEnabled = false
        return set
    }

    // MARK: Coordinator

    @MainActor final class Coordinator: NSObject, @preconcurrency ChartViewDelegate {
        var selection: Binding<Date?>
        var content: Content?
        weak var renderer: ShadedLineRenderer?

        init(selection: Binding<Date?>) { self.selection = selection }

        func chartValueSelected(_ chartView: ChartViewBase, entry: ChartDataEntry, highlight: Highlight) {
            let date = DGLineChart.date(entry.x)
            if selection.wrappedValue != date { selection.wrappedValue = date }
        }

        func chartValueNothingSelected(_ chartView: ChartViewBase) { selection.wrappedValue = nil }

        /// Like the rest of the app's charts, the readout returns to the latest value when the finger lifts.
        func chartViewDidEndPanning(_ chartView: ChartViewBase) {
            chartView.highlightValue(nil)
            selection.wrappedValue = nil
        }
    }
}

/// Day-number x values as short dates ("4 Nov").
private final class DayAxisFormatter: NSObject, AxisValueFormatter {
    let locale: Locale
    init(locale: Locale) { self.locale = locale }

    func stringForValue(_ value: Double, axis: AxisBase?) -> String {
        DGLineChart.date(value).formatted(.dateTime.day().month(.abbreviated).locale(locale))
    }
}

/// The touched point: a white dot with a ring, and its value on a white bubble up and to the left (flipped to stay
/// inside the chart).
final class ValueMarker: MarkerImage {
    var text: (Double) -> String = { "\($0)" }
    private var label = ""

    override func refreshContent(entry: ChartDataEntry, highlight: Highlight) {
        label = text(entry.y)
    }

    override func draw(context: CGContext, point: CGPoint) {
        let ink = UIColor(DSColor.textPrimary)
        let surface = UIColor(DSColor.surface)
        let dot = CGRect(x: point.x - 5.5, y: point.y - 5.5, width: 11, height: 11)
        context.setFillColor(surface.cgColor)
        context.fillEllipse(in: dot.insetBy(dx: -2, dy: -2))
        context.setFillColor(ink.cgColor)
        context.fillEllipse(in: dot)

        let font = UIFont.monospacedDigitSystemFont(ofSize: UIFont.preferredFont(forTextStyle: .footnote).pointSize, weight: .semibold)
        let string = NSAttributedString(string: label, attributes: [.font: font, .foregroundColor: surface])
        let size = string.size()
        let bubble = CGSize(width: size.width + 16, height: size.height + 8)
        let gap: CGFloat = 10
        let bounds = context.boundingBoxOfClipPath
        var origin = CGPoint(x: point.x - bubble.width - gap, y: point.y - bubble.height - gap)
        if origin.x < bounds.minX { origin.x = point.x + gap }
        if origin.y < bounds.minY { origin.y = point.y + gap }
        let rect = CGRect(origin: origin, size: bubble)
        context.addPath(UIBezierPath(roundedRect: rect, cornerRadius: 7).cgPath)
        context.setFillColor(ink.cgColor)
        context.fillPath()
        UIGraphicsPushContext(context)
        string.draw(at: CGPoint(x: rect.minX + 8, y: rect.minY + 4))
        UIGraphicsPopContext()
    }
}

/// Paints the shaded stretches and the outlook band under the lines; DGCharts has no ranged fill of its own.
final class ShadedLineRenderer: LineChartRenderer {
    var bands: [(x: Double, low: Double, high: Double)] = []
    var bandColor: UIColor = .clear
    var shaded: [(start: Double, end: Double)] = []
    var shadeColor: UIColor = .clear

    override func drawData(context: CGContext) {
        if let provider = dataProvider {
            let transformer = provider.getTransformer(forAxis: .right)
            context.saveGState()
            context.clip(to: viewPortHandler.contentRect)
            for zone in shaded {
                let start = transformer.pixelForValues(x: zone.start, y: 0).x
                let end = transformer.pixelForValues(x: zone.end, y: 0).x
                let rect = CGRect(x: start, y: viewPortHandler.contentTop, width: max(end - start, 2), height: viewPortHandler.contentHeight)
                context.setFillColor(shadeColor.cgColor)
                context.fill(rect)
            }
            if bands.count >= 2 {
                let path = CGMutablePath()
                for (index, band) in bands.enumerated() {
                    let point = transformer.pixelForValues(x: band.x, y: band.high)
                    index == 0 ? path.move(to: point) : path.addLine(to: point)
                }
                for band in bands.reversed() { path.addLine(to: transformer.pixelForValues(x: band.x, y: band.low)) }
                path.closeSubpath()
                context.addPath(path)
                context.setFillColor(bandColor.cgColor)
                context.fillPath()
            }
            context.restoreGState()
        }
        super.drawData(context: context)
    }
}
