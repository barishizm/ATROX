import DesignSystem
import StrengthKit
import SwiftUI

// The Profile tab lives in the Workout tab's world (`workoutScreen()`): black ground, flat cards,
// numbers first. Apricot (`highlight`) marks what the user earned (streak, milestones reached). These are the pieces
// only the Profile screens use; the shared ones come from WorkoutStyle and AnalysisStyle.

/// A block of rows separated by hairlines; the rows bring their own padding.
struct ProfileGroup<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .dsChromeSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }
}

/// The hairline between two rows of a `ProfileGroup`, inset past the icon.
struct ProfileDivider: View {
    var inset: CGFloat = 60

    var body: some View {
        Rectangle().fill(DSColor.separator).frame(height: 0.5).padding(.leading, inset)
    }
}

/// A symbol on a small tinted square: the leading mark of a settings or navigation row.
struct ProfileIcon: View {
    let systemImage: String
    var tint: Color = DSColor.accent

    var body: some View {
        Image(systemName: systemImage)
            .font(DSFont.icon(.small))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(tint)
            .frame(width: 30, height: 30)
            .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Icon, title, an optional value on the right and a chevron: the label of a row that opens something.
struct ProfileRowLabel<Trailing: View>: View {
    let title: Text
    let systemImage: String
    var tint: Color = DSColor.accent
    var subtitle: Text?
    var showsChevron = true
    @ViewBuilder var trailing: () -> Trailing

    init(
        _ title: LocalizedStringKey, systemImage: String, tint: Color = DSColor.accent, subtitle: Text? = nil,
        showsChevron: Bool = true, @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.title = Text(title)
        self.systemImage = systemImage
        self.tint = tint
        self.subtitle = subtitle
        self.showsChevron = showsChevron
        self.trailing = trailing
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the largest text the value goes under the title instead of breaking letter by letter beside it.
        let isLarge = typeSize.isAccessibilitySize
        HStack(spacing: Spacing.md) {
            // The largest text needs the width for the words.
            if !isLarge { ProfileIcon(systemImage: systemImage, tint: tint) }
            VStack(alignment: .leading, spacing: 2) {
                title.font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                if let subtitle { subtitle.font(DSFont.footnote).foregroundStyle(DSColor.textSecondary) }
                if isLarge { value }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !isLarge { value }
            if showsChevron { ProfileChevron() }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        .frame(minHeight: HitTarget.button)
        .contentShape(Rectangle())
    }

    private var value: some View {
        trailing().font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
    }
}

/// A row in a `ProfileGroup` that pushes a profile route.
struct ProfileNavRow<Trailing: View>: View {
    let route: ProfileRoute
    let title: LocalizedStringKey
    let systemImage: String
    var tint: Color = DSColor.accent
    var subtitle: Text?
    let identifier: String
    @ViewBuilder var trailing: () -> Trailing

    init(
        _ title: LocalizedStringKey, systemImage: String, route: ProfileRoute, tint: Color = DSColor.accent,
        subtitle: Text? = nil, identifier: String, @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.systemImage = systemImage
        self.route = route
        self.tint = tint
        self.subtitle = subtitle
        self.identifier = identifier
        self.trailing = trailing
    }

    var body: some View {
        NavigationLink(value: route) {
            ProfileRowLabel(title, systemImage: systemImage, tint: tint, subtitle: subtitle, trailing: trailing)
        }
        .buttonStyle(RowPressStyle())
        .accessibilityIdentifier(identifier)
    }
}

struct ProfileChevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(DSFont.icon(.small)).foregroundStyle(DSColor.textTertiary)
            .accessibilityHidden(true)
    }
}

/// One figure of the statistics grid: the number, large, and what it counts, over a hairline. No icon and no box:
/// the four figures read as one table.
struct ProfileStatTile: View {
    let value: String
    let label: Text
    /// The number's colour; white unless the figure has earned one (a running streak, the strength level).
    var tint: Color = DSColor.textPrimary
    var icon = "dumbbell.fill"
    var iconTint: Color = DSColor.accent
    /// This week against the goal: a small ring fills with it.
    var fraction: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: icon).font(DSFont.footnote.weight(.bold)).foregroundStyle(iconTint)
                .frame(width: 32, height: 32).background(iconTint.opacity(0.16), in: Circle())
                .accessibilityHidden(true)
                .padding(.bottom, Spacing.sm)
            Text(verbatim: value)
                .dsHero(.number).foregroundStyle(tint)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            label.font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).lineLimit(1).minimumScaleFactor(0.5)
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            if let fraction { WeekDial(fraction: fraction).frame(width: 32, height: 32).padding(Spacing.md) }
        }
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct WeekDial: View {
    let fraction: Double

    var body: some View {
        ZStack {
            Circle().stroke(DSColor.surfaceOverlay, lineWidth: 5)
            Circle().trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(fraction >= 1 ? DSColor.success : DSColor.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .accessibilityHidden(true)
    }
}

/// The profile picture with the strength level drawn around it: a ring in the level's colour, filled as far as the
/// score has come through that level, and the level's name on a small plate over the bottom edge.
struct LevelAvatar<Picture: View>: View {
    let progress: LevelProgress?
    var size: CGFloat = 96
    @ViewBuilder var picture: () -> Picture
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double = 0

    var body: some View {
        let tint = progress.map { DSColor.level($0.level) } ?? DSColor.textTertiary
        let ring: CGFloat = 5
        ZStack(alignment: .bottom) {
            ZStack {
                Circle().stroke(DSColor.textPrimary.opacity(0.08), lineWidth: ring)
                Circle()
                    .trim(from: 0, to: shown)
                    .stroke(tint, style: StrokeStyle(lineWidth: ring, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                picture()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            }
            .frame(width: size + ring * 2 + 10, height: size + ring * 2 + 10)
            if let progress {
                Text(verbatim: progress.level.localizedName(locale: locale))
                    .font(DSFont.footnote.weight(.bold))
                    .foregroundStyle(DSColor.background)
                    .lineLimit(1)
                    .padding(.horizontal, Spacing.sm)
                    .padding(.vertical, 3)
                    .background(tint, in: Capsule())
                    .overlay(Capsule().strokeBorder(DSColor.background, lineWidth: 2))
                    .offset(y: 8)
            }
        }
        .padding(.bottom, progress == nil ? 0 : 8)
        .onAppear { animate() }
        .onChange(of: progress?.fraction) { animate() }
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(progress == nil)
        .accessibilityLabel(Text(progress.map { $0.level.localizedName(locale: locale) } ?? ""))
    }

    private func animate() {
        let target = progress.map { max($0.fraction, 0.02) } ?? 0
        if reduceMotion { shown = target } else { withMotion(DSMotion.draw) { shown = target } }
    }
}

/// The first letter of a name on a soft circle: the picture before the user has a social profile.
struct InitialAvatar: View {
    let name: String?

    var body: some View {
        ZStack {
            DSColor.surfaceOverlay
            Text(verbatim: String((name ?? "A").prefix(1)).uppercased())
                .font(DSFont.numericLarge)
                .foregroundStyle(DSColor.textPrimary)
        }
        .accessibilityHidden(true)
    }
}

/// A count and what it counts, side by side ("12 followers"); used by the profile header.
struct ProfileCount: View {
    let value: Int
    let label: LocalizedStringKey
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: value.formatted(.number.locale(locale))).font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
            Text(label).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
        .frame(minWidth: 72, minHeight: HitTarget.minimum)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// The page width every Profile screen keeps on wide displays.
    func profileColumn() -> some View {
        frame(maxWidth: 560).frame(maxWidth: .infinity)
    }

    /// A `Form` or `List` on the Profile ground: transparent page, opaque rows like the Workout lists.
    func profileForm() -> some View {
        self
            .scrollContentBackground(.hidden)
            .contentMargins(.top, Spacing.sm, for: .scrollContent)
            .tint(DSColor.accent)
            .workoutScreen()
    }
}
