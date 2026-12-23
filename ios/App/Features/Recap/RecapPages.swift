import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// One page of the recap. Each draws its own numbers when it arrives: the days light up in the order they were trained,
/// the bars rise, the ruler runs to the new best.
struct RecapPageView: View {
    let model: RecapModel
    @Binding var isSharing: Bool
    let close: () -> Void

    private var recap: TrainingRecap { model.recap }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            ground
            VStack(alignment: .leading, spacing: Spacing.lg) {
                Spacer(minLength: 0)
                content
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.top, 84)  // below the bars and the close button
            .padding(.bottom, Spacing.xl)
            .frame(maxWidth: 560, maxHeight: .infinity, alignment: .bottomLeading)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var content: some View {
        switch model.page {
        case .cover: cover
        case .days: days
        case .volume: volume
        case .favourites: favourites
        case .gain: gain
        case .muscles: muscles
        case .score: score
        case .ending: ending
        }
    }

    // MARK: Ground

    @ViewBuilder private var ground: some View {
        switch model.page {
        case .cover: photo(.clap)
        case .favourites: photo(model.art)
        case .gain: photo(.deadlift2)
        case .ending: photo(.chalk)
        case .days, .volume, .muscles, .score: glow
        }
    }

    private func photo(_ art: TrainingArt) -> some View {
        Color.black
            .overlay(alignment: .top) {
                art.image.resizable().scaledToFill()
                    .containerRelativeFrame(.vertical) { height, _ in height * 0.72 }
                    .containerRelativeFrame(.horizontal)
                    .clipped()
                    .overlay {
                        LinearGradient(
                            stops: [
                                .init(color: .black.opacity(0.55), location: 0), .init(color: .clear, location: 0.3),
                                .init(color: .black.opacity(0.35), location: 0.6), .init(color: .black, location: 1),
                            ], startPoint: .top, endPoint: .bottom
                        )
                    }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The light of the night gym behind pages that draw something themselves.
    private var glow: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black
                Ellipse().fill(DSColor.accentFill.opacity(0.4)).frame(width: proxy.size.width * 1.1, height: proxy.size.height * 0.4)
                    .blur(radius: 110).offset(x: -proxy.size.width * 0.3, y: -proxy.size.height * 0.3)
                Ellipse().fill(DSColor.highlightFill.opacity(0.2)).frame(width: proxy.size.width * 0.8, height: proxy.size.height * 0.3)
                    .blur(radius: 110).offset(x: proxy.size.width * 0.4, y: proxy.size.height * 0.05)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Pages

    private var cover: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(recap.period.kind == .year ? "recap.cover.year" : "recap.cover.month").font(DSFont.title)
            figure(model.title, size: recap.period.kind == .year ? 190 : 120)
            Text("recap.cover.message").font(DSFont.headline).foregroundStyle(.white.opacity(0.75))
        }
        .accessibilityElement(children: .combine)
    }

    private var days: some View {
        Group {
            RecapDays(model: model)
            VStack(alignment: .leading, spacing: 0) {
                counted(recap.workouts, size: recap.period.kind == .year ? 110 : 150)
                Text(recap.workouts == 1 ? "recap.workouts.one" : "recap.workouts.other").font(DSFont.title)
                if recap.bestWeekRun > 1 {
                    Text("recap.run \(recap.bestWeekRun)").font(DSFont.headline).foregroundStyle(DSColor.highlight).padding(.top, Spacing.sm)
                }
                if model.hours > 0 {
                    Text("recap.hours \(model.hours)").font(DSFont.headline).foregroundStyle(.white.opacity(0.75)).padding(.top, Spacing.xs)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var volume: some View {
        Group {
            RecapBars(model: model)
            VStack(alignment: .leading, spacing: 0) {
                Text(model.liftsWeight ? "recap.lifted" : "recap.reps").font(DSFont.title)
                // From a number as long as the last one: a shorter one is set larger and would shrink as it counts.
                CountUpText(from: model.total / 2, to: model.total, duration: 1.2, delay: 0.2) { model.totalText($0) }
                    .dsHero(size: 110, weight: .black).foregroundStyle(DSColor.accent).lineLimit(1).minimumScaleFactor(0.4)
                    .padding(.bottom, Spacing.sm)
                if let same = model.sameWeight { Text(same.text).font(DSFont.headline) }
                if let best = recap.bestPart {
                    Text(recap.period.kind == .year ? "recap.best.month \(model.partName(best))" : "recap.best.week \(model.partName(best))")
                        .font(DSFont.headline).foregroundStyle(DSColor.highlight).padding(.top, Spacing.xs)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var favourites: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            Text("recap.favourites").dsHero(size: 52, weight: .black).fixedSize(horizontal: false, vertical: true)
            ForEach(Array(model.favourites.enumerated()), id: \.element.id) { index, item in
                RecapRank(place: index + 1, item: item)
            }
        }
    }

    private var gain: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if let gain = recap.gain {
                Text("recap.gain").font(DSFont.title)
                Text(verbatim: model.gainName).font(DSFont.headline).foregroundStyle(.white.opacity(0.75))
                Text(verbatim: "+" + model.weightText(gain.addedKg)).dsHero(size: 120, weight: .black).foregroundStyle(DSColor.highlight)
                    .lineLimit(1).minimumScaleFactor(0.4)
                    .padding(.bottom, Spacing.sm)
                GoalRuler(fraction: 1).frame(height: 44)
                HStack {
                    Text(verbatim: model.weightText(gain.fromKg)).foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    Text(verbatim: model.weightText(gain.toKg))
                }
                .font(DSFont.numericLarge)
                Text("recap.gain.note").font(DSFont.callout).foregroundStyle(.white.opacity(0.75))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var muscles: some View {
        Group {
            AnatomyFigureView(intensities: model.muscles).frame(maxHeight: 420).frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("recap.muscles").font(DSFont.title)
                ForEach(Array(model.topMuscles.enumerated()), id: \.offset) { index, name in
                    Text(verbatim: name).dsHero(size: 46, weight: .black)
                        .foregroundStyle(index == 0 ? DSColor.accent : .white.opacity(index == 1 ? 0.9 : 0.6))
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var score: some View {
        Group {
            if let to = recap.scoreTo {
                let level = ScoreLevel(score: to)
                PopulationField(score: to)
                VStack(alignment: .leading, spacing: 0) {
                    Text("today.score.title").font(DSFont.title)
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                        CountUpText(from: Int((recap.scoreFrom ?? 0).rounded()), to: Int(to.rounded()), duration: 1.2, delay: 0.4)
                            .dsHero(size: 160, weight: .black)
                        Text(verbatim: level.localizedName(locale: model.locale)).font(DSFont.display).foregroundStyle(DSColor.level(level))
                            .minimumScaleFactor(0.5)
                    }
                    .lineLimit(1)
                    if let from = recap.scoreFrom, to - from >= 1 {
                        Text("recap.score.up \(Int(from.rounded())) \(Int((to - from).rounded()))").font(DSFont.headline).foregroundStyle(DSColor.success)
                    } else {
                        Text("recap.score.note").font(DSFont.headline).foregroundStyle(.white.opacity(0.75))
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var ending: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            MascotView(pose: .trophy, size: 150, popsIn: true)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: model.title).font(DSFont.title)
                figure(model.totalText(model.total), size: 104).foregroundStyle(DSColor.accent)
            }
            HStack(alignment: .top, spacing: Spacing.md) {
                ForEach(model.shareContent.stats) { stat in
                    VStack(alignment: .leading, spacing: 0) {
                        Rectangle().fill(.white.opacity(0.35)).frame(height: 1).padding(.bottom, Spacing.sm)
                        Text(verbatim: stat.value).dsHero(size: 40, weight: .black)
                        Text(LocalizedStringKey(stat.label)).font(DSFont.footnote).foregroundStyle(.white.opacity(0.75))
                    }
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            VStack(spacing: Spacing.sm) {
                PrimaryButton("share.action", systemImage: "square.and.arrow.up") { isSharing = true }.accessibilityIdentifier("recap-share")
                WorkoutQuietButton(title: "recap.again", systemImage: "arrow.counterclockwise") { model.restart() }
                    .accessibilityIdentifier("recap-again")
            }
        }
    }

    private func figure(_ text: String, size: CGFloat) -> some View {
        Text(verbatim: text).dsHero(size: size, weight: .black).lineLimit(1).minimumScaleFactor(0.3)
    }

    private func counted(_ value: Int, size: CGFloat) -> some View {
        CountUpText(to: value, duration: 1.2, delay: 0.2) { $0.formatted(.number.locale(model.locale)) }
            .dsHero(size: size, weight: .black).foregroundStyle(DSColor.accent).lineLimit(1).minimumScaleFactor(0.4)
    }
}

// MARK: - Drawings

/// Every day of the period as a dot, laid out as the calendar it was: twelve small months, or one large one. The trained
/// days light up in the order they came.
private struct RecapDays: View {
    let model: RecapModel
    @State private var lit = 0.0

    private var isYear: Bool { model.recap.period.kind == .year }
    private var months: [Date] { isYear ? model.recap.parts.map(\.start) : [model.recap.period.start] }

    /// The largest size the page has room for; twelve months of six rows are tall on a small phone.
    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach([1, 0.85, 0.7, 0.55], id: \.self) { calendar.frame(maxWidth: (isYear ? 330 : 300) * $0) }
        }
        .layoutPriority(1)
        .onAppear { withMotion(DSMotion.draw.speed(0.4)) { lit = 1 } }
        .accessibilityHidden(true)
    }

    private var calendar: some View {
        let first = day(model.recap.period.start), count = day(model.recap.period.end) - first
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.md + 4), count: isYear ? 3 : 1), spacing: Spacing.sm) {
            ForEach(months, id: \.self) { month in
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    if isYear {
                        Text(verbatim: month.formatted(.dateTime.month(.abbreviated).locale(model.locale))).font(DSFont.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    RecapMonth(
                        monday: WeekPeriod.containing(month, calendar: model.calendar).startDay, first: day(month), length: length(month),
                        trained: model.recap.trainedDays, until: Double(first) + lit * Double(count)
                    )
                    .aspectRatio(7.0 / 6, contentMode: .fit)
                }
            }
        }
    }

    private func day(_ date: Date) -> Int { ScoreCalculator.dayNumber(date, calendar: model.calendar) }
    private func length(_ month: Date) -> Int { model.calendar.range(of: .day, in: .month, for: month)?.count ?? 30 }
}

/// One month, Monday first; `until` is the day the light has come to.
@Animatable
private struct RecapMonth: View {
    @AnimatableIgnored let monday: Int
    @AnimatableIgnored let first: Int
    @AnimatableIgnored let length: Int
    @AnimatableIgnored let trained: Set<Int>
    var until: Double

    var body: some View {
        Canvas { context, size in
            let cell = size.width / 7
            for day in first..<(first + length) {
                let isLit = trained.contains(day) && Double(day) <= until
                let dot = cell * (isLit ? 0.86 : 0.34)
                let place = day - monday
                let rect = CGRect(
                    x: (Double(place % 7) + 0.5) * cell - dot / 2, y: (Double(place / 7) + 0.5) * cell - dot / 2, width: dot, height: dot
                )
                context.fill(Path(ellipseIn: rect), with: .color(isLit ? DSColor.accent : .white.opacity(0.32)))
            }
        }
    }
}

/// The weight of each month (or week) as a bar; the heaviest in the second colour.
private struct RecapBars: View {
    let model: RecapModel
    @State private var isShown = false

    var body: some View {
        let parts = model.recap.parts
        let value: (TrainingRecap.Part) -> Double = { model.liftsWeight ? $0.volumeKg : Double($0.workouts) }
        let peak = max(parts.map(value).max() ?? 1, 1)
        HStack(alignment: .bottom, spacing: Spacing.sm) {
            ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                let isBest = part == model.recap.bestPart
                VStack(spacing: Spacing.sm) {
                    GeometryReader { proxy in
                        RoundedRectangle(cornerRadius: Spacing.xs, style: .continuous)
                            .fill(isBest ? DSColor.highlight : DSColor.accent.opacity(part.workouts == 0 ? 0.25 : 1))
                            .frame(height: max(proxy.size.height * (isShown ? value(part) / peak : 0), 4))
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                    Text(verbatim: model.partInitial(part)).font(DSFont.caption.weight(.semibold))
                        .foregroundStyle(isBest ? DSColor.highlight : .white.opacity(0.75)).lineLimit(1).minimumScaleFactor(0.5)
                }
                .dsAnimation(DSMotion.draw.delay(Double(index) * 0.06), value: isShown)
            }
        }
        .frame(maxHeight: 240)
        .onAppear { isShown = true }
        .accessibilityHidden(true)
    }
}

private struct RecapRank: View {
    let place: Int
    let item: RecapModel.Favourite
    @State private var isShown = false

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.md) {
            Text(verbatim: "\(place)").dsHero(size: 54, weight: .black).foregroundStyle(place == 1 ? DSColor.accent : .white.opacity(0.6))
                .frame(minWidth: 34, alignment: .leading)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(verbatim: item.name).font(DSFont.title).lineLimit(2)
                Text("recap.sets \(item.sets)").font(DSFont.callout).foregroundStyle(.white.opacity(0.75))
                GeometryReader { proxy in
                    Capsule().fill(place == 1 ? DSColor.accent : .white.opacity(0.6)).frame(width: proxy.size.width * (isShown ? item.share : 0))
                }
                .frame(height: 6)
            }
        }
        .dsAnimation(DSMotion.draw.delay(Double(place) * 0.12), value: isShown)
        .onAppear { isShown = true }
        .accessibilityElement(children: .combine)
    }
}
