import DataKit
import DesignSystem
import SwiftUI

/// So many hours without food, the rest of the day with it.
struct FastPlan: Identifiable, Hashable, Sendable {
    let hours: Int

    var id: Int { hours }
    /// "16:8", the name it is known by.
    var label: String { "\(hours):\(24 - hours)" }

    static let all = [12, 14, 16, 18, 20].map(FastPlan.init)
}

extension NutritionModel {
    /// Newest first. One that was ended within the hour was begun by mistake.
    var finishedFasts: [DiaryLogSnapshot] { fasts.filter { $0.input.endedAt != nil && $0.fastedSeconds >= 3_600 } }

    /// The plan of the last fast; before the first one, the middle of the list.
    var usualFast: FastPlan {
        fasts.lazy.compactMap { fast in FastPlan.all.first { Double($0.hours) == fast.input.quantity } }.first
            ?? FastPlan.all[FastPlan.all.count / 2]
    }
}

/// Fasting: when it begins and when it ends, the hours between them on the dial of the day, and how the last ones went.
struct FastingCard: View {
    let model: NutritionModel
    /// For words and symbols; what is filled takes `fill`, which on the light ground is the lighter of the two.
    @Environment(\.diaryTint) private var tint
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isTabSelected) private var isTabSelected
    /// The plan picked here; until then the one of the last fast.
    @State private var picked: FastPlan?
    @State private var isStarting = false
    @State private var asksToEnd = false
    @State private var showsWarning = false

    private var plan: FastPlan { picked ?? model.usualFast }
    private var fill: Color { DSColor.highlightFill }

    var body: some View {
        Card {
            ViewThatFits(in: .vertical) {
                column(showsPast: true)
                // A first fast never begins without the words on who had better not.
                if !model.finishedFasts.isEmpty { column(showsPast: false) }
                ScrollView(.vertical) { column(showsPast: true) }.scrollIndicators(.hidden)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxHeight: .infinity)
        .screenIdentifier("nutrition-fasting")
    }

    private func column(showsPast: Bool) -> some View {
        VStack(spacing: Spacing.md) {
            if let active = model.activeFast { running(active) } else { resting }
            if showsPast { past.fixedSize(horizontal: false, vertical: true) }
        }
    }

    // MARK: Before and during

    /// What the picked plan would mean if it began now.
    @ViewBuilder private var resting: some View {
        TimelineView(.everyMinute) { context in
            VStack(spacing: Spacing.md) {
                FastTimes(start: context.date, end: context.date.addingTimeInterval(Double(plan.hours) * 3_600))
                dial(from: context.date, hours: Double(plan.hours)) {
                    VStack(spacing: Spacing.xs) {
                        RestlessHourglass(color: tint, isStill: reduceMotion || !isTabSelected || !IdleMotion.isAllowed).accessibilityHidden(true)
                        FigureText(LocalizedText.string("nutrition.fasting.hours %lld", locale: locale, plan.hours))
                            .foregroundStyle(DSColor.textPrimary).contentTransition(.numericText())
                    }
                }
            }
        }
        CapsulePicker(items: FastPlan.all, selection: Binding(get: { plan }, set: { picked = $0 }), title: { LocalizedStringKey($0.label) }) {
            "fast-plan-\($0.label)"
        }
        .accessibilityLabel("nutrition.fasting.choose")
        DiaryActionButton("nutrition.fasting.start", fill: fill, action: start)
            .disabled(isStarting)
            .accessibilityIdentifier("nutrition-fasting-start")
    }

    @ViewBuilder private func running(_ fast: DiaryLogSnapshot) -> some View {
        let planned = max(fast.input.quantity * 3_600, 1)
        FastTimes(start: fast.input.at, end: fast.input.at.addingTimeInterval(planned))
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = max(context.date.timeIntervalSince(fast.input.at), 0)
            dial(from: fast.input.at, hours: planned / 3_600, elapsed: elapsed / 3_600) {
                VStack(spacing: Spacing.xxs) {
                    Text(verbatim: Self.clock(elapsed)).font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                    if elapsed >= planned {
                        Text("nutrition.fasting.done").font(DSFont.footnote.weight(.semibold)).foregroundStyle(tint)
                    } else {
                        Text("nutrition.fasting.remaining \(Self.duration(planned - elapsed, locale: locale))")
                            .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        DiaryActionButton("nutrition.fasting.end", fill: fill) {
            // An ended fast cannot be picked up again: before the goal, hours of it hang on one tap.
            if Date().timeIntervalSince(fast.input.at) < planned { asksToEnd = true } else { Task { await model.endFast() } }
        }
        .accessibilityIdentifier("nutrition-fasting-end")
        .confirmationDialog("nutrition.fasting.end.confirm", isPresented: $asksToEnd, titleVisibility: .visible) {
            Button("nutrition.fasting.end", role: .destructive) { Task { await model.endFast() } }
        }
    }

    /// As large as the rest of the card leaves it.
    private func dial(from start: Date, hours: Double, elapsed: Double = 0, @ViewBuilder center: @escaping () -> some View) -> some View {
        FastDial(start: start, hours: hours, elapsed: elapsed, tint: fill, center: center)
            .aspectRatio(1, contentMode: .fit)
            .frame(minHeight: 144, idealHeight: 144, maxHeight: 264)
            .frame(maxHeight: .infinity)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func start() {
        guard !isStarting else { return }
        isStarting = true
        Haptics.play(.light)
        let plan = plan
        Task {
            _ = await model.startFast(hours: Double(plan.hours), label: plan.label)
            isStarting = false
        }
    }

    // MARK: Before this one

    /// The last seven; for someone who has never fasted, who had better not.
    @ViewBuilder private var past: some View {
        let fasts = Array(model.finishedFasts.prefix(7).reversed())
        if let last = fasts.last {
            VStack(spacing: Spacing.sm) {
                HStack(spacing: 0) {
                    if fasts.count > 1 {
                        Text("nutrition.fasting.past")
                    } else {
                        Text("nutrition.fasting.last \(Self.duration(last.fastedSeconds, locale: locale))")
                    }
                    Spacer(minLength: Spacing.sm)
                    warningButton
                }
                .font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                if fasts.count > 1 { FastBars(fasts: fasts, tint: fill) }
            }
        } else if model.activeFast == nil {
            Text("nutrition.fasting.warning").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("fast-warning")
        }
    }

    private var warningButton: some View {
        Button { showsWarning = true } label: {
            Image(systemName: "info.circle").font(DSFont.icon(.regular, weight: .regular))
                .frame(width: HitTarget.minimum, height: HitTarget.minimum, alignment: .trailing).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The touch area is taller than the line it stands on.
        .padding(.vertical, -Spacing.sm - 4)
        .accessibilityLabel("nutrition.fasting.warning.title")
        .accessibilityIdentifier("fast-warning-open")
        .popover(isPresented: $showsWarning) {
            Text("nutrition.fasting.warning").font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true).frame(width: 280).padding(Spacing.md)
                .presentationCompactAdaptation(.popover)
                .accessibilityIdentifier("fast-warning")
        }
    }

    // MARK: Words

    static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        return String(format: "%02d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
    }

    static func duration(_ seconds: TimeInterval, locale: Locale) -> String {
        let minutes = max(Int(seconds / 60), 0)
        return minutes >= 60
            ? LocalizedText.string("history.duration.hours %lld %@", locale: locale, minutes / 60, String(format: "%02d", minutes % 60))
            : LocalizedText.string("history.duration.minutes %lld", locale: locale, minutes)
    }
}

extension DiaryLogSnapshot {
    /// How long a fast that has ended went on.
    var fastedSeconds: TimeInterval { max((input.endedAt ?? input.at).timeIntervalSince(input.at), 0) }
}

/// When it begins and when it ends, each in the middle of its half.
private struct FastTimes: View {
    let start: Date
    let end: Date
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.sm) {
            cell("nutrition.fasting.begins", start)
            cell("nutrition.fasting.ends", end)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func cell(_ title: LocalizedStringKey, _ date: Date) -> some View {
        VStack(spacing: Spacing.xxs) {
            Text(title).font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
            Text(date, format: .dateTime.hour().minute()).font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                .contentTransition(.numericText())
            Text(verbatim: day(date)).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// "Today", "Tomorrow"; a day further away by its date.
    private func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        formatter.doesRelativeDateFormatting = true
        formatter.formattingContext = .standalone
        return formatter.string(from: date)
    }
}

/// The day as a dial, midnight at the top and noon at the foot: the hours of a fast as an arc, and how far it has come.
private struct FastDial<Center: View>: View {
    let start: Date
    let hours: Double
    /// Hours since it began; none before it does.
    var elapsed: Double = 0
    let tint: Color
    @ViewBuilder let center: () -> Center
    @Environment(\.calendar) private var calendar

    private var line: CGFloat { 16 }

    var body: some View {
        ZStack {
            Circle().inset(by: line / 2).stroke(DSColor.separator, lineWidth: line)
            DayTicks().padding(line + 6).foregroundStyle(DSColor.textPrimary.opacity(0.2))
            VStack {
                Image(systemName: "moon.fill")
                Spacer(minLength: 0)
                Image(systemName: "sun.max.fill")
            }
            .font(DSFont.icon(.tiny)).foregroundStyle(DSColor.textTertiary)
            .padding(.vertical, line + 16)
            .accessibilityHidden(true)
            // Planned hours are faint, the ones behind you are full.
            arc(hours).opacity(0.4)
            if elapsed > 0 { arc(elapsed) }
            center().padding(.horizontal, line + 14)
        }
    }

    private func arc(_ hours: Double) -> some View {
        Circle().inset(by: line / 2).trim(from: 0, to: min(max(hours / 24, 0), 1))
            .stroke(tint, style: StrokeStyle(lineWidth: line, lineCap: .round))
            .rotationEffect(.degrees(360 * calendar.shareOfDay(at: start) - 90))
            .accessibilityHidden(true)
    }
}

extension Calendar {
    /// How much of its day is over at `date`: 0 at midnight, a half at noon.
    func shareOfDay(at date: Date) -> Double {
        let time = dateComponents([.hour, .minute], from: date)
        return (Double(time.hour ?? 0) + Double(time.minute ?? 0) / 60) / 24
    }
}

/// A tick for every half hour, the hours longer.
private struct DayTicks: View {
    var body: some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) / 2
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            for index in 0..<48 {
                let angle = Double(index) / 48 * 2 * .pi
                let isHour = index.isMultiple(of: 2)
                let inner = radius - (isHour ? 5 : 2.5)
                var path = Path()
                path.move(to: CGPoint(x: middle.x + radius * sin(angle), y: middle.y - radius * cos(angle)))
                path.addLine(to: CGPoint(x: middle.x + inner * sin(angle), y: middle.y - inner * cos(angle)))
                context.stroke(path, with: .foreground, style: StrokeStyle(lineWidth: isHour ? 1.5 : 1, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The last fasts side by side: the hours over each bar, its day under it. Full colour where the plan was kept.
private struct FastBars: View {
    let fasts: [DiaryLogSnapshot]
    let tint: Color
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .caption2) private var height: CGFloat = 36

    var body: some View {
        let most = fasts.map(\.fastedSeconds).max() ?? 1
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(fasts) { fast in
                let isKept = fast.fastedSeconds >= fast.input.quantity * 3_600
                VStack(spacing: Spacing.xs) {
                    Text(verbatim: "\(Int(fast.fastedSeconds / 3_600))").foregroundStyle(isKept ? DSColor.textPrimary : DSColor.textSecondary)
                    UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
                        .fill(isKept ? tint : tint.opacity(0.35))
                        .frame(width: 20, height: max(height * fast.fastedSeconds / max(most, 1), 4))
                    Text(ended(fast), format: .dateTime.day().month(.abbreviated)).foregroundStyle(DSColor.textSecondary)
                }
                .font(DSFont.axis).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(ended(fast), format: .dateTime.day().month(.wide)))
                .accessibilityValue(Text(verbatim: FastingCard.duration(fast.fastedSeconds, locale: locale)))
            }
        }
        // Seven columns: beyond this size a day no longer fits under its bar.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func ended(_ fast: DiaryLogSnapshot) -> Date { fast.input.endedAt ?? fast.input.at }
}
