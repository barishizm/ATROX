import DataKit
import DesignSystem
import SwiftUI

/// The moving pictures of the first visit. Each is drawn on the same canvas, scaled to the room there is, and runs through its
/// beats again and again; with Reduce Motion it stands on the last one.
private struct SetupStage<Content: View>: View {
    /// The last beat; the first is 0.
    let last: Int
    var pace: Duration = .milliseconds(900)
    var rest: Duration = .seconds(2.4)
    @ViewBuilder let content: (Int) -> Content
    @State private var beat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let side: CGFloat = 340

    var body: some View {
        GeometryReader { proxy in
            content(beat)
                .frame(width: side, height: side)
                .scaleEffect(min(proxy.size.width / side, proxy.size.height / side, 1.35))
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        // A picture, not text to read: its size follows the screen.
        .dynamicTypeSize(.large)
        .task {
            guard !reduceMotion else { return beat = last }
            while !Task.isCancelled {
                for next in 0...last {
                    withMotion(DSMotion.move) { beat = next }
                    try? await Task.sleep(for: next == last ? rest : pace)
                    if Task.isCancelled { return }
                }
            }
        }
    }
}

/// A food and its calories, as the app finds them.
private struct FoodTag: View {
    let name: LocalizedStringKey
    let kcal: Int

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Text(name).foregroundStyle(DSColor.textPrimary)
            Text(verbatim: "\(kcal) kcal").foregroundStyle(DSColor.textSecondary).monospacedDigit()
        }
        .font(DSFont.footnote.weight(.semibold))
        .lineLimit(1).fixedSize()
        .padding(.horizontal, Spacing.sm + 2).padding(.vertical, Spacing.xs + 2)
        .background(DSColor.surfaceRaised, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
    }
}

// MARK: - Diary

/// Three meals land in the day; the gauge and the macros go along.
struct DiaryStage: View {
    private struct Logged { let meal: MealType; let kcal, carbs, protein, fat: Double }

    private let day = [
        Logged(meal: .breakfast, kcal: 430, carbs: 44, protein: 26, fat: 17),
        Logged(meal: .lunch, kcal: 640, carbs: 68, protein: 48, fat: 19),
        Logged(meal: .dinner, kcal: 590, carbs: 52, protein: 44, fat: 23),
    ]

    var body: some View {
        SetupStage(last: day.count) { beat in
            let eaten = day.prefix(beat)
            VStack(spacing: Spacing.md) {
                CalorieGauge(consumed: eaten.reduce(0) { $0 + $1.kcal }, target: 2200, width: 184)
                HStack(spacing: Spacing.sm) {
                    MacroBar(title: "nutrition.macro.carbs", grams: eaten.reduce(0) { $0 + $1.carbs }, target: 240, tint: DSColor.nutritionCarbs)
                    MacroBar(title: "nutrition.macro.protein", grams: eaten.reduce(0) { $0 + $1.protein }, target: 150, tint: DSColor.nutritionProtein)
                    MacroBar(title: "nutrition.macro.fat", grams: eaten.reduce(0) { $0 + $1.fat }, target: 70, tint: DSColor.nutritionFat)
                }
                HStack(spacing: Spacing.sm) {
                    ForEach(day.indices, id: \.self) { index in tile(day[index], isLogged: index < beat) }
                }
            }
        }
        .environment(\.diaryTint, DSColor.nutritionGreen)
    }

    private func tile(_ logged: Logged, isLogged: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
        return Color.black
            .overlay { Image(logged.meal.photoName).resizable().scaledToFill() }
            .overlay { LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom) }
            .overlay(alignment: .bottomLeading) {
                Text(verbatim: "\(Int(logged.kcal)) kcal").font(DSFont.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(.white)
                    .padding(Spacing.sm)
            }
            .frame(height: 72)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.14)))
            .opacity(isLogged ? 1 : 0)
            .scaleEffect(isLogged ? 1 : 0.8)
            .offset(y: isLogged ? 0 : 28)
    }
}

// MARK: - Photo

/// A plate is looked at, what lies on it gets its name, and the sum stands under it.
struct PhotoStage: View {
    var body: some View {
        SetupStage(last: 5, pace: .milliseconds(750)) { beat in
            VStack(spacing: Spacing.md) {
                plate(beat)
                HStack(spacing: Spacing.md) {
                    Text(verbatim: "553 kcal").font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                    MacroLine(protein: 46, carbs: 52, fat: 16).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
                .opacity(beat == 5 ? 1 : 0).offset(y: beat == 5 ? 0 : 12)
            }
        }
    }

    private func plate(_ beat: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        return Image("MealLunchPhoto").resizable().scaledToFill()
            .frame(width: 340, height: 270)
            .clipShape(shape)
            .overlay {
                // The line runs down once, before anything has a name.
                LinearGradient(colors: [.white.opacity(0), .white.opacity(0.5)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 64)
                    .overlay(alignment: .bottom) { Rectangle().fill(.white).frame(height: 2) }
                    .offset(y: beat == 0 ? -170 : 170)
                    .animation(beat == 0 ? nil : .easeInOut(duration: 0.9), value: beat == 0)
            }
            .clipShape(shape)
            .overlay { ViewfinderCorners().stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)).padding(Spacing.md) }
            .overlay { tag("nutrition.setup.food.chicken", 248, at: CGPoint(x: 120, y: 165), shown: beat >= 2) }
            .overlay { tag("nutrition.setup.food.bulgur", 165, at: CGPoint(x: 235, y: 100), shown: beat >= 3) }
            .overlay { tag("nutrition.setup.food.chickpeas", 140, at: CGPoint(x: 210, y: 220), shown: beat >= 4) }
    }

    private func tag(_ name: LocalizedStringKey, _ kcal: Int, at point: CGPoint, shown: Bool) -> some View {
        FoodTag(name: name, kcal: kcal)
            .scaleEffect(shown ? 1 : 0.5).opacity(shown ? 1 : 0)
            .position(point)
    }
}

private struct ViewfinderCorners: Shape {
    func path(in rect: CGRect) -> Path {
        let arm: CGFloat = 26, radius: CGFloat = 14
        var path = Path()
        for (x, y) in [(rect.minX, rect.minY), (rect.maxX, rect.minY), (rect.maxX, rect.maxY), (rect.minX, rect.maxY)] {
            let right: CGFloat = x == rect.minX ? 1 : -1, down: CGFloat = y == rect.minY ? 1 : -1
            path.move(to: CGPoint(x: x, y: y + down * arm))
            path.addLine(to: CGPoint(x: x, y: y + down * radius))
            path.addQuadCurve(to: CGPoint(x: x + right * radius, y: y), control: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x + right * arm, y: y))
        }
        return path
    }
}

// MARK: - Voice

/// What is said appears word for word, and each food gets its line.
struct VoiceStage: View {
    private let foods: [(said: LocalizedStringKey, name: LocalizedStringKey, kcal: Int)] = [
        ("nutrition.setup.voice.said1", "nutrition.setup.food.eggs", 156),
        ("nutrition.setup.voice.said2", "nutrition.setup.food.bread", 75),
        ("nutrition.setup.voice.said3", "nutrition.setup.food.banana", 105),
    ]

    var body: some View {
        SetupStage(last: foods.count, pace: .seconds(1.1)) { beat in
            VStack(spacing: Spacing.lg) {
                Waveform(isLoud: beat < foods.count).frame(height: 76)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(foods.indices, id: \.self) { index in
                        Text(foods[index].said).opacity(index <= beat ? 1 : 0)
                    }
                }
                .font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: Spacing.sm) {
                    ForEach(foods.indices, id: \.self) { index in
                        row(foods[index].name, foods[index].kcal, isShown: index < beat)
                    }
                }
            }
        }
    }

    private func row(_ name: LocalizedStringKey, _ kcal: Int, isShown: Bool) -> some View {
        HStack {
            Text(name).foregroundStyle(DSColor.textPrimary)
            Spacer()
            Text(verbatim: "\(kcal) kcal").foregroundStyle(DSColor.textSecondary).monospacedDigit()
        }
        .font(DSFont.subheadline.weight(.semibold))
        .padding(.horizontal, Spacing.md).frame(height: 40)
        .background(DSColor.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
        .opacity(isShown ? 1 : 0).offset(x: isShown ? 0 : 40)
    }
}

private struct Waveform: View {
    let isLoud: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 5) {
                ForEach(0..<30, id: \.self) { index in
                    let x = Double(index)
                    // Two waves that never meet the same way, quieter towards the ends.
                    let swing = abs(sin(time * 5 + x * 0.7) * sin(time * 2.3 + x * 0.31))
                    let envelope = sin(.pi * (x + 0.5) / 30)
                    Capsule().fill(.white).frame(width: 5, height: 6 + (isLoud ? 70 : 6) * swing * envelope)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .dsAnimation(DSMotion.move, value: isLoud)
    }
}

// MARK: - Water

/// Glass by glass the tank fills; then the sun comes out and the goal rises.
struct WaterStage: View {
    let unit: WaterUnit
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let cups = ["WaterGlass", "WaterBottleSmall", "WaterBottle", "WaterBottleSport"]
    private let goalMl = 2500.0

    var body: some View {
        SetupStage(last: 5) { beat in
            let drunk = unit.cupsMl.prefix(min(beat, 4)).reduce(0, +)
            let isHot = beat == 5
            VStack(spacing: Spacing.md) {
                tank(drunk: drunk, goal: isHot ? goalMl + 300 : goalMl, isHot: isHot)
                HStack(spacing: Spacing.md) {
                    ForEach(cups.indices, id: \.self) { index in
                        Image(cups[index]).resizable().scaledToFit().frame(width: 40, height: 40)
                            .frame(width: 60, height: 60)
                            .background(DSColor.surfaceRaised, in: Circle())
                            .overlay(Circle().strokeBorder(DSColor.nutritionWater, lineWidth: beat == index + 1 ? 3 : 0))
                            .scaleEffect(beat == index + 1 ? 1.12 : 1)
                    }
                }
            }
        }
    }

    private func tank(drunk: Double, goal: Double, isHot: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        let level = min(max(drunk / goal, 0.05), 1)
        let size = CGSize(width: 340, height: 256)
        return TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            let phase = context.date.timeIntervalSinceReferenceDate * 2.2
            ZStack {
                DSColor.surface
                WaterSurface(level: level, phase: -phase * 0.8 + 1.7).fill(DSColor.nutritionWater.opacity(0.35))
                WaterSurface(level: level, phase: phase)
                    .fill(LinearGradient(colors: [DSColor.nutritionWater, DSColor.nutritionWaterDeep], startPoint: .top, endPoint: .bottom))
            }
        }
        .overlay {
            VStack(spacing: Spacing.xs) {
                Text(verbatim: unit.total(ml: drunk, locale: locale)).font(DSFont.fitted(size.height * 0.19)).contentTransition(.numericText(value: drunk))
                Text("nutrition.water.goal \(unit.total(ml: goal, locale: locale))").font(DSFont.headline).contentTransition(.numericText(value: goal))
            }
            .foregroundStyle(DSColor.textPrimary)
        }
        .overlay(alignment: .topTrailing) {
            Image(systemName: "sun.max.fill").font(DSFont.icon(.huge)).foregroundStyle(DSColor.flameCore)
                .rotationEffect(.degrees(isHot ? 0 : -90)).scaleEffect(isHot ? 1 : 0.3).opacity(isHot ? 1 : 0)
                .padding(Spacing.md)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.14)))
    }
}

// MARK: - Recipes

/// The recipes of the app pass by like cards in a hand.
struct RecipesStage: View {
    @Environment(AppContainer.self) private var container
    @State private var recipes: [Recipe] = []

    /// Pictures that look unlike each other.
    private static let shown = ["salmon_teriyaki_bowl", "menemen", "burrito_bowl", "tavuk_sis_bulgur", "greek_yogurt_bowl"]

    var body: some View {
        SetupStage(last: max(Self.shown.count - 1, 0), pace: .seconds(1.4), rest: .seconds(1.4)) { beat in
            ZStack {
                ForEach(Array(recipes.enumerated()), id: \.element.id) { index, recipe in
                    let place = place(of: index, front: beat)
                    RecipeCard(recipe: recipe, featured: true)
                        .frame(width: 232, height: 290)
                        .scaleEffect(1 - 0.14 * abs(place))
                        .rotationEffect(.degrees(place * 6))
                        .offset(x: place * 96, y: abs(place) * 10)
                        .opacity(abs(place) > 1 ? 0 : 1)
                        .zIndex(-abs(place))
                }
            }
        }
        .onAppear {
            let all = RecipesModel(content: container.contentStore).all
            let picked = Self.shown.compactMap { id in all.first { $0.id == id } }
            recipes = picked.count > 2 ? picked : Array(all.prefix(Self.shown.count))
        }
    }

    /// 0 in front, −1 and 1 beside it. The last card is followed by the first.
    private func place(of index: Int, front: Int) -> Double {
        let count = max(recipes.count, 1)
        let ahead = ((index - front) % count + count) % count
        return Double(ahead > count / 2 ? ahead - count : ahead)
    }
}

// MARK: - Health

/// A beating heart, and what was burned beside what was eaten.
struct HealthStage: View {
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let burned = [0, 120, 265, 412]
    private let monitor = CGSize(width: 340, height: 190)

    var body: some View {
        SetupStage(last: burned.count - 1) { beat in
            VStack(spacing: Spacing.lg) {
                ZStack {
                    PulseLine().trim(from: 0, to: beat == 0 ? 0 : 1)
                        .stroke(DSColor.atLimit.opacity(0.55), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                        .animation(beat == 0 ? nil : .easeInOut(duration: 1.8), value: beat == 0)
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
                        Image(systemName: "heart.fill").font(DSFont.fitted(monitor.height * 0.62)).foregroundStyle(DSColor.atLimit)
                            .shadow(color: .black.opacity(0.6), radius: 18)
                            .scaleEffect(1 + 0.1 * Self.beat(at: context.date.timeIntervalSinceReferenceDate))
                    }
                }
                .frame(width: monitor.width, height: monitor.height)
                HStack(spacing: Spacing.sm) {
                    figure(1660, "nutrition.summary.eaten", "fork.knife", DSColor.nutritionGreen)
                    figure(burned[beat], "nutrition.summary.burned", "flame.fill", DSColor.flame)
                }
            }
        }
    }

    /// Two quick strokes, then a pause.
    private static func beat(at time: Double) -> Double {
        let t = time.truncatingRemainder(dividingBy: 1.1)
        return exp(-pow((t - 0.12) / 0.07, 2)) + 0.6 * exp(-pow((t - 0.36) / 0.08, 2))
    }

    private func figure(_ kcal: Int, _ title: LocalizedStringKey, _ symbol: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Label { Text(title).foregroundStyle(DSColor.textSecondary) } icon: { Image(systemName: symbol).foregroundStyle(color) }
                .font(DSFont.subheadline)
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text(kcal, format: .number.locale(locale)).font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                    .contentTransition(.numericText(value: Double(kcal)))
                Text("nutrition.unit.kcal").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DSColor.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
    }
}

/// The line of a heartbeat across the picture.
private struct PulseLine: Shape {
    func path(in rect: CGRect) -> Path {
        let points: [(CGFloat, CGFloat)] = [
            (0, 0.5), (0.1, 0.5), (0.14, 0.38), (0.18, 0.5), (0.22, 0.12), (0.27, 0.86), (0.31, 0.5),
            (0.69, 0.5), (0.73, 0.38), (0.77, 0.5), (0.81, 0.12), (0.86, 0.86), (0.9, 0.5), (1, 0.5),
        ]
        var path = Path()
        path.addLines(points.map { CGPoint(x: rect.minX + rect.width * $0.0, y: rect.minY + rect.height * $0.1) })
        return path
    }
}
