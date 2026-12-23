import SwiftUI
import WidgetKit

// The three widgets of P096. Taps open the app through `widgetURL` (`atrox://…`, parsed by `DeepLink`).

/// Header line used by the small and medium widgets.
private struct Caption: View {
    let key: LocalizedStringKey
    var body: some View {
        Text(key).font(.caption2.weight(.semibold)).textCase(.uppercase).foregroundStyle(.secondary).lineLimit(1)
    }
}

private struct Placeholder: View {
    let state: WidgetContentState
    var body: some View {
        VStack(spacing: 4) {
            Image("MascotWelcome").resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit().frame(height: 72)
                .accessibilityHidden(true)
            Text(state == .signedOut ? "widget.state.signedout" : "widget.state.noscore")
                .font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// One hundred people of the user's sex, age and body weight, one dot each; the ones they are stronger than are lit and
/// they are the white dot. The same picture as `PopulationField` in the app.
private struct Crowd: View {
    static let columns = [1, 1, 1, 2, 2, 3, 4, 5, 6, 7, 7, 7, 8, 7, 7, 7, 6, 5, 4, 3, 2, 2, 1, 1, 1]
    let score: Int
    let color: Color

    var body: some View {
        Canvas { context, size in
            let pitch = min(size.width / CGFloat(Self.columns.count), size.height / 8)
            let left = (size.width - pitch * CGFloat(Self.columns.count)) / 2
            let user = min(max(score, 0), 99)
            var person = 0
            for (column, count) in Self.columns.enumerated() {
                for row in 0..<count {
                    let radius = pitch * (person == user ? 0.46 : 0.34)
                    let center = CGPoint(x: left + (CGFloat(column) + 0.5) * pitch, y: size.height - (CGFloat(row) + 0.5) * pitch)
                    let dot = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                    context.fill(dot, with: .color(person == user ? .white : person < user ? color : .white.opacity(0.18)))
                    person += 1
                }
            }
        }
        .aspectRatio(CGFloat(Self.columns.count) / 8, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

// MARK: Strength Score

struct ScoreWidget: Widget {
    static let kind = "ATROXScoreWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: SnapshotProvider()) { entry in
            ScoreWidgetView(entry: entry)
                .widgetURL(WidgetLink.tab("analysis"))
                .containerBackground(for: .widget) { NightLight(glow: LiveStyle.level(entry.snapshot?.score?.level).opacity(0.3)) }
        }
        .configurationDisplayName("widget.score.name")
        .description("widget.score.description")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

struct ScoreWidgetView: View {
    let entry: SnapshotEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let score = entry.snapshot?.score, entry.state == .ready {
            if family == .accessoryCircular {
                ZStack {
                    AccessoryWidgetBackground()
                    Gauge(value: Double(score.value), in: 0...100) {
                        Text("widget.score.short")
                    } currentValueLabel: {
                        Text(verbatim: "\(score.value)").font(.title3.bold().monospacedDigit())
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                }
            } else if family == .accessoryRectangular {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(verbatim: "\(score.value)").font(.system(size: 26, weight: .black).width(.condensed).monospacedDigit())
                        Text(verbatim: score.levelName ?? "").font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    Crowd(score: score.value, color: .white.opacity(0.65)).widgetAccentable()
                }
            } else if family == .systemMedium {
                HStack(spacing: 16) {
                    numbers(score, size: 72).fixedSize(horizontal: true, vertical: false)
                    Crowd(score: score.value, color: LiveStyle.level(score.level)).frame(maxWidth: .infinity)
                }
                .foregroundStyle(.white)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    numbers(score, size: 46).layoutPriority(1)
                    Spacer(minLength: 2)
                    Crowd(score: score.value, color: LiveStyle.level(score.level))
                }
                .foregroundStyle(.white)
            }
        } else if family == .accessoryCircular {
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "gauge.with.dots.needle.0percent")
            }
        } else if family == .accessoryRectangular {
            Text(entry.state == .signedOut ? "widget.state.signedout" : "widget.state.noscore").font(.caption)
        } else {
            Placeholder(state: entry.state).foregroundStyle(.white)
        }
    }

    private func numbers(_ score: WidgetSnapshot.Score, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Caption(key: "widget.score.name")
            Text(verbatim: "\(score.value)").font(.system(size: size, weight: .black).width(.condensed).monospacedDigit())
                .minimumScaleFactor(0.6).lineLimit(1)
            HStack(spacing: 6) {
                if let name = score.levelName { Text(verbatim: name).foregroundStyle(LiveStyle.level(score.level)) }
                if score.isProvisional {
                    Text("widget.score.provisional").foregroundStyle(.secondary)
                } else if let change = score.change, change != 0 {
                    Text(verbatim: change > 0 ? "+\(change)" : "−\(abs(change))").monospacedDigit().foregroundStyle(.secondary)
                }
            }
            .font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

// MARK: Today's workout

struct TodayWorkoutWidget: Widget {
    static let kind = "ATROXTodayWorkoutWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: SnapshotProvider()) { entry in
            TodayWorkoutView(entry: entry)
                .widgetURL(entry.snapshot?.next.map { WidgetLink.startWorkout($0) } ?? WidgetLink.tab("workout"))
                .containerBackground(for: .widget) { DayPhoto(art: entry.state == .signedOut ? nil : entry.snapshot?.next?.art) }
        }
        .configurationDisplayName("widget.today.name")
        .description("widget.today.description")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

/// The photograph the day wears in the app, darkened where the words stand: from the left on the wide widget, from below
/// on the others.
private struct DayPhoto: View {
    let art: String?
    @Environment(\.widgetFamily) private var family

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let isWide = family == .systemMedium
            let width = isWide ? size.width * 0.72 : size.width
            let height = max(width * 1.25, size.height)
            let focus = PhotoFocus.of(art ?? "")
            ZStack(alignment: .topTrailing) {
                Color.black
                if let art {
                    Image("Train" + art.prefix(1).uppercased() + art.dropFirst()).resizable().scaledToFill()
                        .frame(width: width, height: height)
                        // The subject a little above the middle, never past the edge of the picture.
                        .offset(y: min(0, max(size.height - height, size.height * (isWide ? 0.5 : 0.4) - height * focus)))
                        .frame(width: width, height: size.height, alignment: .top)
                        .clipped()
                }
                LinearGradient(
                    stops: isWide
                        ? [.init(color: .black, location: 0.28), .init(color: .black.opacity(0.55), location: 0.55),
                           .init(color: .black.opacity(0.1), location: 1)]
                        : [.init(color: .black.opacity(0.35), location: 0), .init(color: .black.opacity(0.1), location: 0.3),
                           .init(color: .black.opacity(0.88), location: family == .systemLarge ? 0.62 : 0.85), .init(color: .black, location: 1)],
                    startPoint: isWide ? .leading : .top, endPoint: isWide ? .trailing : .bottom
                )
            }
        }
    }
}

struct TodayWorkoutView: View {
    let entry: SnapshotEntry
    @Environment(\.widgetFamily) private var family

    private var day: WidgetSnapshot.PlannedDay? { entry.snapshot?.next }

    var body: some View {
        Group {
            if entry.state == .signedOut {
                Placeholder(state: .signedOut)
            } else {
                switch family {
                case .systemSmall: small
                case .systemLarge: large
                default: medium
                }
            }
        }
        .foregroundStyle(.white)
    }

    private var caption: some View {
        Caption(key: entry.snapshot?.trainedToday(at: entry.date) == true ? "widget.today.done" : "widget.today.next")
    }

    private func name(size: CGFloat) -> some View {
        Group {
            if let day { Text(verbatim: day.dayName) } else { Text("widget.today.noplan") }
        }
        .font(.system(size: day == nil ? size * 0.55 : size, weight: .black).width(.condensed))
        .lineLimit(2).minimumScaleFactor(0.6)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Spacer(minLength: 0)
                Image(systemName: "play.fill").font(.footnote.weight(.bold))
                    .frame(width: 32, height: 32).buttonGround(Circle())
                    .accessibilityLabel(Text("widget.today.start"))
            }
            Spacer(minLength: 0)
            name(size: 30)
            if let day { Text("widget.today.exercises \(day.exerciseCount)").font(.caption.weight(.medium)).opacity(0.75) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 2) {
            caption
            name(size: 32)
            if let exercises = day?.exercises, !exercises.isEmpty {
                Text(verbatim: exercises.prefix(2).joined(separator: "\n")).font(.footnote).opacity(0.75).lineLimit(2)
            }
            Spacer(minLength: 4)
            StartPill()
        }
        .frame(maxWidth: 190, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 0)
            caption
            name(size: 44)
            if let day {
                ForEach(Array((day.exercises ?? []).prefix(4).enumerated()), id: \.offset) { _, exercise in
                    Text(verbatim: exercise).font(.subheadline.weight(.medium)).opacity(0.85).lineLimit(1)
                }
                if day.exerciseCount > 4 {
                    Text("widget.today.exercises \(day.exerciseCount)").font(.caption).opacity(0.6)
                }
            }
            HStack(spacing: 12) {
                StartPill()
                Spacer(minLength: 0)
                if let snapshot = entry.snapshot {
                    VStack(alignment: .trailing, spacing: 5) {
                        Text("widget.weekly.progress \(entry.weeklyDone) \(snapshot.weeklyGoal)").font(.caption.weight(.semibold)).opacity(0.85)
                        WeekSegments(done: entry.weeklyDone, goal: snapshot.weeklyGoal).frame(width: 110)
                    }
                }
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension View {
    func buttonGround(_ shape: some Shape) -> some View { modifier(ButtonGround(shape: shape)) }
}

/// The blue of a button. A tinted or clear Home Screen turns every full colour into white, and the white word on it would be
/// gone; there the ground is only a veil.
private struct ButtonGround<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.widgetRenderingMode) private var mode

    func body(content: Content) -> some View {
        content.background(mode == .fullColor ? LiveStyle.accentFill : .white.opacity(0.22), in: shape)
    }
}

private struct StartPill: View {
    var body: some View {
        Label("widget.today.start", systemImage: "play.fill")
            .font(.subheadline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 16).padding(.vertical, 9)
            .buttonGround(Capsule())
    }
}

/// One bar per workout of the weekly goal; the ones done are lit.
private struct WeekSegments: View {
    let done: Int
    let goal: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<min(max(goal, 1), 7), id: \.self) { index in
                Capsule().fill(index < done ? LiveStyle.accent : .white.opacity(0.18)).frame(height: 6)
            }
        }
        .widgetAccentable()
        .accessibilityHidden(true)
    }
}

// MARK: Weekly goal and streak

struct WeeklyGoalWidget: Widget {
    static let kind = "ATROXWeeklyGoalWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: SnapshotProvider()) { entry in
            WeeklyGoalView(entry: entry)
                .widgetURL(WidgetLink.tab("today"))
                .containerBackground(for: .widget) { NightLight() }
        }
        .configurationDisplayName("widget.weekly.name")
        .description("widget.weekly.description")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}

/// The two lights of the app's stage, blue and apricot, on black.
private struct NightLight: View {
    var glow = LiveStyle.accentFill.opacity(0.55)

    var body: some View {
        ZStack {
            Color(red: 0.03, green: 0.035, blue: 0.05)
            RadialGradient(colors: [glow, .clear], center: UnitPoint(x: 0.9, y: 0.9), startRadius: 0, endRadius: 150)
            RadialGradient(colors: [Color(red: 0.94, green: 0.56, blue: 0.29).opacity(0.16), .clear], center: .topLeading, startRadius: 0, endRadius: 130)
        }
    }
}

struct WeeklyGoalView: View {
    let entry: SnapshotEntry
    @Environment(\.widgetFamily) private var family

    /// The mascot follows the week: a trophy once the goal is met, a flex on a day that is done, otherwise it is lifting.
    private var mascot: String {
        if entry.weeklyProgress >= 1 { return "MascotTrophy" }
        return entry.snapshot?.trainedToday(at: entry.date) == true ? "MascotFlex" : "MascotLift"
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                if let snapshot = entry.snapshot {
                    Gauge(value: entry.weeklyProgress) {
                        Image(systemName: "dumbbell.fill")
                    } currentValueLabel: {
                        Text(verbatim: "\(entry.weeklyDone)/\(snapshot.weeklyGoal)").font(.caption.bold().monospacedDigit())
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                } else {
                    Image(systemName: "dumbbell")
                }
            }
        case .accessoryRectangular:
            if let snapshot = entry.snapshot {
                VStack(alignment: .leading, spacing: 2) {
                    Text("widget.weekly.name").font(.caption2.weight(.semibold)).textCase(.uppercase)
                    Text("widget.weekly.progress \(entry.weeklyDone) \(snapshot.weeklyGoal)").font(.headline)
                    Gauge(value: entry.weeklyProgress) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
                    Text("widget.weekly.streak \(snapshot.streakWeeks)").font(.caption2)
                }
            } else {
                Text("widget.state.signedout").font(.caption)
            }
        default:
            if let snapshot = entry.snapshot { small(snapshot) } else { Placeholder(state: .signedOut).foregroundStyle(.white) }
        }
    }

    private func small(_ snapshot: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "\(entry.weeklyDone)/\(snapshot.weeklyGoal)")
                .font(.system(size: 44, weight: .black).width(.condensed).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
            Text("widget.weekly.workouts").font(.caption.weight(.medium)).opacity(0.7)
            Spacer(minLength: 0)
            Text("widget.weekly.streak \(snapshot.streakWeeks)").font(.caption.weight(.semibold)).monospacedDigit()
                .foregroundStyle(LiveStyle.level(4)).lineLimit(2)
                .frame(maxWidth: 62, alignment: .leading)
                .opacity(snapshot.streakWeeks > 0 ? 1 : 0)
            WeekSegments(done: entry.weeklyDone, goal: snapshot.weeklyGoal).padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .bottomTrailing) {
            Image(mascot).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit()
                .frame(width: 78, height: 78).offset(x: 10, y: -13)
                .accessibilityHidden(true)
        }
        .foregroundStyle(.white)
    }
}

// MARK: Previews

#Preview("Score", as: .systemSmall) {
    ScoreWidget()
} timeline: {
    SnapshotEntry.sample
    SnapshotEntry.noScore
    SnapshotEntry.signedOut
}

#Preview("Today", as: .systemMedium) {
    TodayWorkoutWidget()
} timeline: {
    SnapshotEntry.sample
    SnapshotEntry.signedOut
}

#Preview("Weekly", as: .systemSmall) {
    WeeklyGoalWidget()
} timeline: {
    SnapshotEntry.sample
    SnapshotEntry.signedOut
}
