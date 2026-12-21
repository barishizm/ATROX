@preconcurrency import DGCharts
import DesignSystem
import SwiftUI
import UIKit

/// A DGCharts line chart laid out like Apple Health's measurement charts: a thin purple line with a hollow ring on
/// every point (marked points in the highlight colour), a framed plot with solid value lines and dashed date lines,
/// the values on the right and the dates under the dashed lines. The line comes in from the left edge when there is
/// a point before the window. Touching the chart draws a line through the nearest point and moves `selection` to
/// it; lifting the finger after a drag clears it.
struct DGLineChart: UIViewRepresentable {
    struct Point: Equatable {
        var date: Date
        var value: Double
        var isMarked = false
    }

    /// How the date lines are labelled.
    enum TickStyle: Equatable {
        /// "Tue" under each day.
        case weekday
        /// "23" under each week start.
        case dayOfMonth
        /// "Jul" under each month start.
        case month
        /// "J" under each month start.
        case monthInitial
    }

    struct Content: Equatable {
        var points: [Point]
        /// The last point before the window: only the line towards it is drawn.
        var lead: Point?
        var window: ClosedRange<Date>
        var ticks: [Date]
        var tickStyle: TickStyle
        var locale: Locale = .current
    }

    let content: Content
    @Binding var selection: Date?

    func makeCoordinator() -> Coordinator { Coordinator(selection: $selection) }

    func makeUIView(context: Context) -> LineChartView {
        let chart = LineChartView()
        chart.renderer = ClippedLineRenderer(dataProvider: chart, animator: chart.chartAnimator, viewPortHandler: chart.viewPortHandler)
        chart.xAxisRenderer = TickXAxisRenderer(
            viewPortHandler: chart.viewPortHandler, axis: chart.xAxis, transformer: chart.getTransformer(forAxis: .left)
        )
        chart.delegate = context.coordinator
        let marker = PointMarker()
        marker.chartView = chart
        chart.marker = marker
        Self.style(chart)
        return chart
    }

    func updateUIView(_ chart: LineChartView, context: Context) {
        context.coordinator.selection = $selection
        // Rebuilding the data drops the highlight, so only do it when the content itself changed (not on a scrub).
        guard context.coordinator.content != content else { return }
        let hadContent = context.coordinator.content != nil
        context.coordinator.content = content
        Self.load(content, into: chart)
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
        let rule = UIColor(DSColor.separator)
        chart.backgroundColor = .clear
        chart.noDataText = ""
        chart.legend.enabled = false
        chart.chartDescription.enabled = false
        chart.minOffset = 0
        chart.extraTopOffset = 10
        chart.extraBottomOffset = 2
        chart.drawBordersEnabled = true
        chart.borderColor = rule
        chart.borderLineWidth = 0.5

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
        yAxis.gridColor = rule
        yAxis.gridLineWidth = 0.5
        yAxis.labelFont = caption
        yAxis.labelTextColor = UIColor(DSColor.textSecondary)
        yAxis.xOffset = 6

        let xAxis = chart.xAxis
        xAxis.labelPosition = .bottom
        xAxis.drawAxisLineEnabled = false
        xAxis.drawGridLinesEnabled = true
        xAxis.gridColor = rule
        xAxis.gridLineWidth = 0.5
        xAxis.gridLineDashLengths = [2, 2]
        xAxis.labelFont = caption
        xAxis.labelTextColor = UIColor(DSColor.textSecondary)
        xAxis.avoidFirstLastClippingEnabled = false
        xAxis.yOffset = 6
    }

    private static func load(_ content: Content, into chart: LineChartView) {
        let ink = UIColor(DSColor.chartLine)
        var sets: [LineChartDataSet] = []

        if let lead = content.lead, let first = content.points.first {
            sets.append(line([ChartDataEntry(x: x(lead.date), y: lead.value), ChartDataEntry(x: x(first.date), y: first.value)], color: ink))
        }

        let points = line(content.points.map { ChartDataEntry(x: x($0.date), y: $0.value, data: $0.isMarked) }, color: ink)
        points.highlightEnabled = true
        points.highlightColor = UIColor(DSColor.textSecondary)
        points.highlightLineWidth = 1
        points.drawHorizontalHighlightIndicatorEnabled = false
        points.drawVerticalHighlightIndicatorEnabled = true
        points.drawCirclesEnabled = true
        points.circleRadius = 4.5
        points.circleHoleRadius = 3
        points.circleHoleColor = UIColor(DSColor.surface)
        points.circleColors = content.points.map { $0.isMarked ? UIColor(DSColor.highlight) : ink }
        sets.append(points)

        let values = content.points.map(\.value) + (content.lead.map { [$0.value] } ?? [])
        if let low = values.min(), let high = values.max() {
            let scale = Self.valueScale(low: low, high: high)
            chart.rightAxis.axisMinimum = scale.min
            chart.rightAxis.axisMaximum = scale.max
            chart.rightAxis.setLabelCount(4, force: true)
            chart.rightAxis.valueFormatter = DefaultAxisValueFormatter(decimals: scale.step < 1 ? 1 : 0)
        }
        chart.xAxis.axisMinimum = x(content.window.lowerBound)
        chart.xAxis.axisMaximum = x(content.window.upperBound)
        (chart.xAxisRenderer as? TickXAxisRenderer)?.ticks = content.ticks.map(x)
        chart.xAxis.valueFormatter = TickFormatter(style: content.tickStyle, locale: content.locale)

        chart.data = LineChartData(dataSets: sets)
    }

    private static func line(_ entries: [ChartDataEntry], color: UIColor) -> LineChartDataSet {
        let set = LineChartDataSet(entries: entries, label: "")
        set.axisDependency = .right
        set.setColor(color)
        set.lineWidth = 2
        set.lineCapType = .round
        set.mode = .linear
        set.drawCirclesEnabled = false
        set.drawValuesEnabled = false
        set.highlightEnabled = false
        return set
    }

    /// Four round value lines with the data in the middle, like Health's 75 / 80 / 85 / 90: the scale spans at
    /// least a tenth of the value so a flat line stays flat instead of being blown up to fill the chart.
    nonisolated static func valueScale(low: Double, high: Double) -> (min: Double, max: Double, step: Double) {
        let span = max(high - low, abs(high) * 0.1, 1e-6)
        let magnitude = pow(10, floor(log10(span / 3)))
        let steps = [1, 2, 2.5, 5, 10, 20, 25, 50].map { $0 * magnitude }
        for step in steps where step * 3 >= span {
            let bottom = floor(((low + high) / 2 - step * 1.5) / step) * step
            if bottom <= low, bottom + step * 3 >= high { return (bottom, bottom + step * 3, step) }
        }
        let step = steps.last ?? 1
        let bottom = floor(low / step) * step
        return (bottom, bottom + step * 3, step)
    }

    // MARK: Coordinator

    @MainActor final class Coordinator: NSObject, @preconcurrency ChartViewDelegate {
        var selection: Binding<Date?>
        var content: Content?

        init(selection: Binding<Date?>) { self.selection = selection }

        func chartValueSelected(_ chartView: ChartViewBase, entry: ChartDataEntry, highlight: Highlight) {
            let date = DGLineChart.date(entry.x)
            if selection.wrappedValue != date { selection.wrappedValue = date }
        }

        func chartValueNothingSelected(_ chartView: ChartViewBase) { selection.wrappedValue = nil }

        /// Like the rest of the app's charts, the readout returns to the summary when the finger lifts.
        func chartViewDidEndPanning(_ chartView: ChartViewBase) {
            chartView.highlightValue(nil)
            selection.wrappedValue = nil
        }
    }
}

/// Date-line labels: weekday, day of month, month or month initial.
private final class TickFormatter: NSObject, AxisValueFormatter {
    let style: DGLineChart.TickStyle
    let locale: Locale
    private let calendar: Calendar

    init(style: DGLineChart.TickStyle, locale: Locale) {
        self.style = style
        self.locale = locale
        var calendar = Calendar.current
        calendar.locale = locale
        self.calendar = calendar
    }

    func stringForValue(_ value: Double, axis: AxisBase?) -> String {
        // Ticks sit on midnight; nudge into the day so a rounding error cannot land on the day before.
        let date = DGLineChart.date(value + 0.01)
        switch style {
        case .weekday: return date.formatted(.dateTime.weekday(.abbreviated).locale(locale))
        case .dayOfMonth: return date.formatted(.dateTime.day().locale(locale))
        case .month: return date.formatted(.dateTime.month(.abbreviated).locale(locale))
        case .monthInitial: return calendar.veryShortStandaloneMonthSymbols[calendar.component(.month, from: date) - 1]
        }
    }
}

/// Puts the dashed date lines exactly on the given ticks and writes each label just right of its line, as Health
/// does.
final class TickXAxisRenderer: XAxisRenderer {
    var ticks: [Double] = []

    override func computeAxisValues(min: Double, max: Double) {
        axis.entries = ticks
        axis.centeredEntries = ticks
        computeSize()
    }

    override func drawLabel(
        context: CGContext, formattedLabel: String, x: CGFloat, y: CGFloat, attributes: [NSAttributedString.Key: Any],
        constrainedTo size: CGSize, anchor: CGPoint, angleRadians: CGFloat
    ) {
        let width = (formattedLabel as NSString).size(withAttributes: attributes).width
        super.drawLabel(
            context: context, formattedLabel: formattedLabel, x: x + width / 2 + 3, y: y, attributes: attributes,
            constrainedTo: size, anchor: anchor, angleRadians: angleRadians
        )
    }
}

/// The touched point, drawn filled in its own colour.
final class PointMarker: MarkerImage {
    private var marked = false

    override func refreshContent(entry: ChartDataEntry, highlight: Highlight) {
        marked = entry.data as? Bool ?? false
    }

    override func draw(context: CGContext, point: CGPoint) {
        let fill = UIColor(marked ? DSColor.highlight : DSColor.chartLine)
        let dot = CGRect(x: point.x - 5.5, y: point.y - 5.5, width: 11, height: 11)
        context.setFillColor(UIColor(DSColor.surface).cgColor)
        context.fillEllipse(in: dot.insetBy(dx: -2, dy: -2))
        context.setFillColor(fill.cgColor)
        context.fillEllipse(in: dot)
    }
}

/// Keeps the line inside the plot, so the stretch coming in from a point before the window stops at the frame.
final class ClippedLineRenderer: LineChartRenderer {
    override func drawData(context: CGContext) {
        context.saveGState()
        context.clip(to: viewPortHandler.contentRect)
        super.drawData(context: context)
        context.restoreGState()
    }
}
