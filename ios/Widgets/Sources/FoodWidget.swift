import SwiftUI
import WidgetKit

// The day's calories and water (`WidgetFood`). "+" adds a cup without opening the app; the camera opens the app's own.

struct FoodEntry: TimelineEntry {
    let date: Date
    /// As it stands at `date`, water added here included; nil = signed out, or not opened since the update.
    let food: WidgetFood?

    static let sample = FoodEntry(date: .now, food: WidgetFood(
        userId: UUID(), day: Calendar.current.startOfDay(for: .now), eatenKcal: 1420, targetKcal: 2350, proteinG: 96, proteinTargetG: 150,
        waterMl: 1400, waterGoalMl: 2600, cupMl: 200, usesOunces: false
    ))
}

struct FoodProvider: TimelineProvider {
    func placeholder(in context: Context) -> FoodEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (FoodEntry) -> Void) {
        completion(context.isPreview ? .sample : FoodEntry(date: .now, food: Self.food(at: .now)))
    }

    /// Now, and an empty day from midnight on. The app reloads it when something is logged.
    func getTimeline(in context: Context, completion: @escaping (Timeline<FoodEntry>) -> Void) {
        let now = Date()
        let calendar = Calendar.current
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now.addingTimeInterval(86_400)
        completion(Timeline(
            entries: [now, midnight].map { FoodEntry(date: $0, food: Self.food(at: $0)) }, policy: .after(midnight.addingTimeInterval(3600))
        ))
    }

    static func food(at date: Date) -> WidgetFood? {
        WidgetFoodStore.appGroup()?.read()?.seen(at: date).adding(WaterInbox.appGroup()?.waiting() ?? [])
    }
}

struct FoodWidget: Widget {
    /// `AppContainer.foodWidgetKind` in the app.
    static let kind = "ATROXFoodWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: FoodProvider()) { entry in
            FoodWidgetView(food: entry.food)
                .widgetURL(WidgetLink.tab("nutrition"))
                .containerBackground(for: .widget) { LiveStyle.night }
        }
        .configurationDisplayName("widget.food.name")
        .description("widget.food.description")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

struct FoodWidgetView: View {
    let food: WidgetFood?
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let food {
            switch family {
            case .accessoryCircular: circular(food).privacySensitive()
            case .accessoryRectangular: rectangular(food).privacySensitive()
            case .systemMedium: medium(food)
            default: small(food)
            }
        } else if family == .accessoryCircular {
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "fork.knife")
            }
        } else if family == .accessoryRectangular {
            Text("widget.state.signedout").font(DSFont.footnote)
        } else {
            VStack(spacing: 4) {
                Image("MascotWelcome").resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit().frame(height: 72).accessibilityHidden(true)
                Text("widget.state.signedout").font(DSFont.footnote).multilineTextAlignment(.center).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).foregroundStyle(.white)
        }
    }

    // MARK: Home Screen

    private func small(_ food: WidgetFood) -> some View {
        VStack(spacing: 6) {
            CalorieArc(food: food, width: 96).frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            WaterButton(food: food)
        }
        .foregroundStyle(.white)
    }

    private func medium(_ food: WidgetFood) -> some View {
        HStack(spacing: 18) {
            CalorieArc(food: food, width: 118)
            VStack(alignment: .leading, spacing: 10) {
                protein(food)
                WaterButton(food: food)
                Link(destination: WidgetLink.tab("nutrition/camera")) {
                    Label("widget.food.camera", systemImage: "camera.fill")
                        .font(DSFont.footnote.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .buttonGround(Capsule())
                }
            }
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.white)
    }

    private func protein(_ food: WidgetFood) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text("widget.food.protein").font(DSFont.footnote).opacity(0.7)
                Spacer(minLength: 4)
                Text(verbatim: food.proteinTargetG.map { "\(food.proteinG) / \($0) g" } ?? "\(food.proteinG) g")
                    .font(DSFont.footnote.weight(.semibold)).monospacedDigit()
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            Bar(share: food.proteinProgress, color: .white)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Lock Screen

    private func circular(_ food: WidgetFood) -> some View {
        Gauge(value: food.progress) {
            Image(systemName: "fork.knife")
        } currentValueLabel: {
            Text(verbatim: "\(abs(food.leftKcal ?? food.eatenKcal))").font(DSFont.numericSmall).minimumScaleFactor(0.6)
        }
        .gaugeStyle(.accessoryCircular)
        .accessibilityLabel(Text(food.caption))
        .accessibilityValue(Text(verbatim: "\(abs(food.leftKcal ?? food.eatenKcal)) kcal"))
    }

    private func rectangular(_ food: WidgetFood) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(abs(food.leftKcal ?? food.eatenKcal), format: .number).font(DSFont.headline).monospacedDigit()
                Text(food.caption).font(DSFont.footnote)
            }
            Gauge(value: food.progress) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity).widgetAccentable()
            Label { Text(verbatim: food.waterText()) } icon: { Image(systemName: "drop.fill") }.font(DSFont.footnote).monospacedDigit()
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension WidgetFood {
    var caption: LocalizedStringKey {
        guard let leftKcal else { return "widget.food.eaten" }
        return leftKcal >= 0 ? "widget.food.left" : "widget.food.over"
    }
}

/// The gauge of the diary: open at the bottom, white, warm near the target and red at it.
private struct CalorieArc: View {
    let food: WidgetFood
    let width: CGFloat
    private let start = 135.0, sweep = 270.0

    var body: some View {
        let line = width * 0.09
        ZStack {
            arc(1).stroke(.white.opacity(0.16), lineWidth: line)
            arc(food.progress).stroke(heat, lineWidth: line).widgetAccentable()
        }
        .padding(line / 2)
        .frame(width: width, height: width)
        .overlay {
            VStack(spacing: 0) {
                Text(abs(food.leftKcal ?? food.eatenKcal), format: .number)
                    .font(DSFont.fitted(width * 0.25)).monospacedDigit().contentTransition(.numericText())
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(food.caption).font(DSFont.axis).opacity(0.7).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, line * 1.6)
        }
        // The circle is open at the bottom; the empty part takes no room.
        .frame(height: width * 0.86, alignment: .top)
        .accessibilityElement(children: .combine)
    }

    private func arc(_ share: Double) -> some Shape {
        Circle().trim(from: 0, to: sweep / 360 * share).rotation(.degrees(start))
    }

    private var heat: AngularGradient {
        AngularGradient(
            stops: [
                .init(color: .white, location: 0), .init(color: .white, location: 0.5),
                .init(color: LiveStyle.nearLimit, location: 0.75), .init(color: LiveStyle.atLimit, location: 0.93),
            ],
            center: .center, startAngle: .degrees(start), endAngle: .degrees(start + sweep)
        )
    }
}

/// The day's water; the whole line is the button that adds a cup.
private struct WaterButton: View {
    let food: WidgetFood

    var body: some View {
        Button(intent: AddWaterIntent(food: food)) {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 4) {
                        Image(systemName: "drop.fill").foregroundStyle(LiveStyle.water)
                        Text(verbatim: food.waterText()).monospacedDigit().contentTransition(.numericText())
                    }
                    .font(DSFont.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    Bar(share: food.waterProgress, color: LiveStyle.water)
                }
                Image(systemName: "plus").font(DSFont.footnote.weight(.bold))
                    .frame(width: 30, height: 30)
                    .background(.white.opacity(0.16), in: Circle())
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("intent.water.title"))
        .accessibilityValue(Text(verbatim: food.waterText()))
        .accessibilityHint(Text(verbatim: food.cupText()))
    }
}

private struct Bar: View {
    let share: Double
    let color: Color

    var body: some View {
        Capsule().fill(.white.opacity(0.16)).frame(height: 5)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in Capsule().fill(color).frame(width: proxy.size.width * share) }
            }
            .widgetAccentable()
            .accessibilityHidden(true)
    }
}

#Preview("Food", as: .systemMedium) {
    FoodWidget()
} timeline: {
    FoodEntry.sample
    FoodEntry(date: .now, food: nil)
}
