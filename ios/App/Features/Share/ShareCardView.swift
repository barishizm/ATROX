import DesignSystem
import StrengthKit
import SwiftUI

/// The card in the chosen style (P084). Laid out at the export size (1080 wide), so what the user previews scaled down is
/// exactly what is shared.
struct ShareCardView: View {
    let content: ShareCardContent
    let options: ShareCardOptions

    var body: some View {
        Group {
            if options.style == .night {
                NightShareCard(content: content, options: options)
            } else {
                PosterShareCard(content: content, options: options)
            }
        }
        .frame(width: options.format.size.width, height: options.format.size.height)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("share-card")
    }
}

/// The type of the card, in points of its 1080-point canvas.
private enum CardType {
    case mark, label, note, stat, title, figure

    func font(isStory: Bool) -> Font {
        switch self {
        case .mark: DSFont.fitted(size(isStory), weight: .bold)
        case .label, .note: DSFont.fitted(size(isStory), weight: .medium)
        case .stat, .title, .figure: DSFont.fitted(size(isStory), weight: .bold)
        }
    }

    private func size(_ isStory: Bool) -> CGFloat {
        switch self {
        case .mark: 44
        case .label: 36
        case .note: 30
        case .stat: 60
        case .title: isStory ? 60 : 48
        case .figure: isStory ? 210 : 160
        }
    }
}

/// Dark, one accent, brand mark, an "estimated score" note that stays readable at story size.
private struct NightShareCard: View {
    let content: ShareCardContent
    let options: ShareCardOptions

    private var size: CGSize { options.format.size }
    private var isStory: Bool { options.format == .story }
    private var ink: Color { .white }
    private var muted: Color { Color.white.opacity(0.68) }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.05, blue: 0.07), Color(red: 0.11, green: 0.09, blue: 0.10)],
                startPoint: .top, endPoint: .bottom
            )
            RadialGradient(
                colors: [DSColor.accent.opacity(0.28), .clear], center: .top, startRadius: 40, endRadius: size.height * 0.7
            )
            VStack(spacing: 0) {
                header
                Spacer(minLength: 0)
                hero
                Spacer(minLength: 0)
                if !content.stats.isEmpty { statsRow.padding(.bottom, isStory ? 56 : 28) }
                footer
            }
            .padding(.horizontal, 88)
            .padding(.vertical, isStory ? 120 : 72)
        }
    }

    // MARK: Parts

    private var header: some View {
        HStack {
            Text(verbatim: "ATROX").font(CardType.mark.font(isStory: isStory)).foregroundStyle(ink)
            Spacer()
            Text(content.kindKey).font(CardType.label.font(isStory: isStory)).foregroundStyle(DSColor.accent)
        }
    }

    @ViewBuilder private var hero: some View {
        VStack(spacing: isStory ? 36 : 20) {
            if let score = content.score {
                ring(score)
            } else if let headline = content.headline {
                Image(systemName: content.kind == .record ? "trophy.fill" : "dumbbell.fill")
                    .font(CardType.title.font(isStory: isStory)).imageScale(.large).foregroundStyle(DSColor.highlight)
                Text(verbatim: headline).font(CardType.figure.font(isStory: isStory))
                    .foregroundStyle(ink).minimumScaleFactor(0.4).lineLimit(1)
            }
            if !content.title.isEmpty {
                Text(verbatim: content.title).font(CardType.title.font(isStory: isStory)).foregroundStyle(ink)
                    .multilineTextAlignment(.center).minimumScaleFactor(0.5).lineLimit(2)
            }
            if let level = content.level {
                Text(verbatim: level).font(CardType.label.font(isStory: isStory)).foregroundStyle(muted)
            }
            if options.showsReference, let reference = content.referenceLabel {
                Text(verbatim: reference).font(CardType.label.font(isStory: isStory)).foregroundStyle(muted).multilineTextAlignment(.center)
            }
            if options.showsBodyweight, let bodyweight = content.bodyweightText {
                Text(verbatim: bodyweight).font(CardType.label.font(isStory: isStory)).foregroundStyle(muted)
            }
        }
    }

    private func ring(_ score: Int) -> some View {
        let diameter: CGFloat = isStory ? 600 : 420
        let color = DSColor.level(ScoreLevel(score: Double(score)))
        return ZStack {
            Circle().stroke(Color.white.opacity(0.12), lineWidth: 36)
            Circle().trim(from: 0, to: Double(score) / 100)
                .stroke(color, style: StrokeStyle(lineWidth: 36, lineCap: .round)).rotationEffect(.degrees(-90))
            Text(verbatim: "\(score)").font(DSFont.fitted(diameter * 0.4)).foregroundStyle(ink)
        }
        .frame(width: diameter, height: diameter)
    }

    private var statsRow: some View {
        HStack(spacing: 24) {
            ForEach(content.stats) { stat in
                VStack(spacing: 6) {
                    if stat.isVerbatim {
                        Text(verbatim: stat.label).font(CardType.mark.font(isStory: isStory)).foregroundStyle(ink)
                    } else {
                        Text(verbatim: stat.value).font(CardType.stat.font(isStory: isStory)).foregroundStyle(ink)
                        Text(LocalizedStringKey(stat.label)).font(CardType.note.font(isStory: isStory)).foregroundStyle(muted)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: Radius.xl))
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            if options.showsName, let name = content.displayName, !name.isEmpty {
                Text(verbatim: name).font(CardType.label.font(isStory: isStory)).foregroundStyle(ink)
            }
            if content.score != nil {
                // Small but readable: the number is an estimate, not a measurement.
                Text("share.estimated").font(CardType.note.font(isStory: isStory)).foregroundStyle(muted)
            }
        }
    }
}

extension ShareCardContent {
    var kindKey: LocalizedStringKey {
        switch kind {
        case .overall: "share.kind.overall"
        case .exercise: "share.kind.exercise"
        case .record: "share.kind.record"
        case .weekly: "share.kind.weekly"
        case .workout: "share.kind.workout"
        case .recap: "share.kind.recap"
        }
    }
}

/// A gym poster: everything set flush left on the lower third, the number as large as the width allows, over the
/// photograph, the lit body, or nothing at all.
private struct PosterShareCard: View {
    let content: ShareCardContent
    let options: ShareCardOptions

    private var size: CGSize { options.format.size }
    private var isStory: Bool { options.format == .story }
    private let margin: CGFloat = 76

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            ground
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(verbatim: "ATROX").font(CardType.mark.font(isStory: isStory))
                    Spacer()
                    Text(content.kindKey).font(CardType.label.font(isStory: isStory))
                }
                Spacer(minLength: 0)
                words
            }
            .padding(.horizontal, margin)
            .padding(.top, isStory ? 150 : margin)
            .padding(.bottom, isStory ? 190 : margin)
        }
        .foregroundStyle(.white)
        // On somebody's own photo the words have to stand on any colour.
        .shadow(color: .black.opacity(options.style == .clear ? 0.55 : 0), radius: 14, y: 4)
    }

    @ViewBuilder private var ground: some View {
        switch options.style {
        case .clear:
            Color.clear
        case .figure:
            ZStack(alignment: .top) {
                Color.black
                HStack(spacing: 0) {
                    Ellipse().fill(DSColor.accentFill.opacity(0.42))
                    Ellipse().fill(DSColor.highlightFill.opacity(0.24))
                }
                .frame(height: size.height * 0.62).blur(radius: 150)
                AnatomyFigureView(intensities: content.muscles)
                    .frame(height: size.height * (isStory ? 0.50 : 0.56))
                    .padding(.top, isStory ? 250 : 140)
            }
        case .photo, .night:
            ZStack {
                Color.black
                content.art.image.resizable().scaledToFill()
                    .frame(width: size.width, height: isStory ? size.height * 0.78 : size.height)
                    .clipped()
                    .frame(maxHeight: .infinity, alignment: .top)
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.45), location: 0), .init(color: .clear, location: 0.22),
                        .init(color: .black.opacity(0.1), location: isStory ? 0.42 : 0.3),
                        .init(color: .black.opacity(0.9), location: isStory ? 0.72 : 0.78), .init(color: .black, location: 1),
                    ], startPoint: .top, endPoint: .bottom
                )
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: isStory ? 28 : 14) {
            if !content.title.isEmpty {
                Text(verbatim: content.title).font(CardType.title.font(isStory: isStory)).lineLimit(2).minimumScaleFactor(0.6)
            }
            if let figure = content.headline ?? content.score.map({ "\($0)" }) {
                Text(verbatim: figure).font(CardType.figure.font(isStory: isStory))
                    .lineLimit(1).minimumScaleFactor(0.3)
                    .foregroundStyle(content.score == nil ? DSColor.accent : DSColor.level(ScoreLevel(score: Double(content.score ?? 0))))
            }
            VStack(alignment: .leading, spacing: 8) {
                if let level = content.level { Text(verbatim: level).font(CardType.mark.font(isStory: isStory)) }
                Group {
                    if options.showsReference, let reference = content.referenceLabel { Text(verbatim: reference) }
                    if options.showsBodyweight, let bodyweight = content.bodyweightText { Text(verbatim: bodyweight) }
                    if options.showsName, let name = content.displayName, !name.isEmpty { Text(verbatim: name) }
                }
                .font(CardType.label.font(isStory: isStory)).opacity(0.75)
            }
            if !content.stats.isEmpty { stats.padding(.top, isStory ? 30 : 12) }
            if content.score != nil {
                Text("share.estimated").font(CardType.note.font(isStory: isStory)).opacity(0.75)
            }
        }
    }

    private var stats: some View {
        HStack(alignment: .top, spacing: 36) {
            ForEach(content.stats) { stat in
                VStack(alignment: .leading, spacing: 6) {
                    Rectangle().fill(.white.opacity(0.35)).frame(height: 3).padding(.bottom, 14)
                    if stat.isVerbatim {
                        Text(verbatim: stat.label).font(CardType.mark.font(isStory: isStory))
                    } else {
                        Text(verbatim: stat.value).font(CardType.stat.font(isStory: isStory))
                        Text(LocalizedStringKey(stat.label)).font(CardType.note.font(isStory: isStory)).opacity(0.75)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
