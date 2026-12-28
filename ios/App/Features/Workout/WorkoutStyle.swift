import DataKit
import DesignSystem
import SwiftUI

// One world for the whole app (docs/00-KARARLAR.md 16b): a black ground, hairlines and space, numbers first.
// White is for actions; brass (`highlight`) only marks what the user did (trained days, records).

extension View {
    /// The app's ground: plain black (a light grey in the light appearance), DesignSystem cards and buttons drawn flat.
    func workoutScreen() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(DSColor.background.ignoresSafeArea())
    }

    /// A list row on the black ground: the same lit surface as `Card`.
    func workoutListRow() -> some View {
        listRowBackground(LitRowGround())
            .listRowSeparatorTint(DSColor.separator)
    }
}

/// A form on the app's ground, its rows on the same surface as `Card`.
struct WorkoutForm<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        Form { Group { content() }.workoutListRow() }.workoutScreen()
    }
}

extension View {
    /// Ground of a bar docked at the bottom edge. It is longer than the bar by itself: a background that asks for the safe
    /// area is a few frames late under the home indicator while the bar is moving.
    func dockGround(_ color: Color) -> some View {
        background(alignment: .top) { color.padding(.bottom, -Spacing.xxl) }
    }

    /// The same for a panel that rises over the page: round shoulders, lit from above.
    func dockPanel() -> some View {
        background(alignment: .top) {
            let shape = UnevenRoundedRectangle(topLeadingRadius: Radius.xl, topTrailingRadius: Radius.xl, style: .continuous)
            shape.fill(LinearGradient(colors: [DSColor.surfaceRaised, DSColor.surface], startPoint: .top, endPoint: .bottom))
                .overlay(shape.strokeBorder(
                    LinearGradient(colors: [DSColor.textPrimary.opacity(0.18), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.3)), lineWidth: 1
                ))
                .shadow(color: .black.opacity(0.35), radius: 18, y: -6)
                .padding(.bottom, -Spacing.xxl)
        }
    }
}

/// The two lamps of the room behind a figure, white, the left one brighter. A light page has none: there it would be a smudge.
struct StageLight: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 0) {
            Ellipse().fill(DSColor.accentFill.opacity(0.10))
            Ellipse().fill(DSColor.accentFill.opacity(0.05))
        }
        .blur(radius: 70)
        .opacity(colorScheme == .dark ? 1 : 0)
        .padding(.vertical, Spacing.xl)
        .accessibilityHidden(true)
    }
}

/// Side by side, or one under the other when the largest text no longer leaves room for two columns.
struct AdaptiveRow<Content: View>: View {
    var alignment: VerticalAlignment = .top
    var spacing: CGFloat = Spacing.xl
    @ViewBuilder let content: () -> Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.sm) { content() }
        } else {
            HStack(alignment: alignment, spacing: spacing) { content() }
        }
    }
}

/// Title on the left, round glass controls on the right; every tab root with a date or a name uses it.
struct WorkoutHeader<Controls: View>: View {
    let title: Text
    /// Used when `title` does not fit on one line.
    let shortTitle: Text
    /// The ground under the controls, where it differs from the one under the title (a photograph that ends between them).
    var controlsScheme: ColorScheme?
    @ViewBuilder let controls: () -> Controls

    var body: some View {
        HStack(spacing: Spacing.sm) {
            ViewThatFits(in: .horizontal) {
                title.lineLimit(1)
                // Shortened for the eye only.
                shortTitle.lineLimit(1).accessibilityLabel(title)
                shortTitle.lineLimit(1).minimumScaleFactor(0.5).accessibilityLabel(title)
            }
            .font(DSFont.title).foregroundStyle(DSColor.textPrimary)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.sm)
            GlassEffectContainer(spacing: Spacing.xs) {
                HStack(spacing: Spacing.sm) { controls() }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            // On the container: that is what the glass takes its shade from.
            .transformEnvironment(\.colorScheme) { if let controlsScheme { $0 = controlsScheme } }
        }
    }
}

/// What marks the chosen side of a switch: the tinted glass of the buttons, on a track that is no glass itself.
struct PickerThumb: View {
    var body: some View { Color.clear.dsControlGlass(DSButtonShape(), lifts: false) }
}

/// Two or three choices in a button-shaped track with a glass thumb.
struct CapsulePicker<Item: Hashable & Identifiable>: View {
    let items: [Item]
    @Binding var selection: Item
    let title: (Item) -> LocalizedStringKey
    let identifier: (Item) -> String
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                let selected = selection == item
                Button { withMotion(DSMotion.move) { selection = item } } label: {
                    Text(title(item)).font(DSFont.headline).lineLimit(1).minimumScaleFactor(0.6)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .padding(.horizontal, Spacing.xs)
                        .foregroundStyle(selected ? DSColor.onGlass : DSColor.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                        .background {
                            if selected { PickerThumb().matchedGeometryEffect(id: "pill", in: pill) }
                        }
                        .contentShape(DSButtonShape())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier(identifier(item))
            }
        }
        .padding(Spacing.xxs)
        .dsSurface(DSButtonShape())
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
    }
}

/// The one filled action of a Workout block.
struct WorkoutActionButton: View {
    let title: Text
    var systemImage: String?
    var isLoading = false
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: LocalizedStringKey, systemImage: String? = nil, isLoading: Bool = false, action: @escaping () -> Void) {
        self.title = Text(title)
        self.systemImage = systemImage
        self.isLoading = isLoading
        self.action = action
    }

    init(verbatim title: Text, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Button {
            Haptics.play(.light)
            action()
        } label: {
            HStack(spacing: Spacing.sm) {
                if isLoading {
                    ProgressView().foregroundStyle(DSColor.onAccent)
                } else if let systemImage {
                    Image(systemName: systemImage).accessibilityHidden(true)
                }
                title.lineLimit(typeSize.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.6)
            }
        }
        .buttonStyle(.dsGlass(.primary))
    }
}

/// The thinly tinted button for the second action next to a `WorkoutActionButton`.
struct WorkoutQuietButton: View {
    let title: LocalizedStringKey
    var systemImage: String?
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.play(.light)
            action()
        } label: {
            WorkoutQuietLabel(title: title, systemImage: systemImage)
        }
        .buttonStyle(.dsGlass(.clear))
    }
}

/// The words of `WorkoutQuietButton`, for navigation links; they take `.buttonStyle(.dsGlass(.clear))`.
struct WorkoutQuietLabel: View {
    let title: LocalizedStringKey
    var systemImage: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: Spacing.sm) {
            if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
            Text(title).lineLimit(typeSize.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.6)
        }
    }
}

/// The round "…" that opens a menu, the same glass as an icon button.
struct MenuGlyph: View {
    var body: some View {
        Image(systemName: "ellipsis").font(DSFont.icon(.regular)).foregroundStyle(DSColor.onGlass)
            .frame(width: HitTarget.minimum, height: HitTarget.minimum)
            .dsControlGlass(Circle())
    }
}

/// Shrinks a little while pressed.
struct PressScaleStyle: ButtonStyle {
    var anchor: UnitPoint = .center

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1, anchor: anchor)
            .dsAnimation(DSMotion.press, value: configuration.isPressed)
    }
}

/// A row inside a group that navigates: a faint wash while the finger is down, so the tap reads before the push.
struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(DSColor.textPrimary.opacity(configuration.isPressed ? 0.08 : 0))
            .dsAnimation(DSMotion.press, value: configuration.isPressed)
    }
}

/// A figure over its label ("18" / "sets"): numbers lead, the label stays small.
struct WorkoutFigure: View {
    let value: String
    let label: LocalizedStringKey
    var alignment: HorizontalAlignment = .leading
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // The largest text stacks the figures, so each reads as one line where it fits: "4 exercises".
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) { parts }
                    VStack(alignment: alignment, spacing: Spacing.xxs) { parts }
                }
            } else {
                VStack(alignment: alignment, spacing: Spacing.xxs) { parts }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var parts: some View {
        Text(verbatim: value).font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
            .contentTransition(.numericText())
        Text(label).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
    }
}

/// The one-point rule between rows that sit straight on the black ground.
struct WorkoutHairline: View {
    var body: some View {
        DSColor.separator.frame(height: 1).accessibilityHidden(true)
    }
}

/// A section title in the Workout tab: plain headline, optional trailing control; no eyebrow labels.
struct WorkoutSectionTitle<Trailing: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var trailing: () -> Trailing

    init(_ title: LocalizedStringKey, @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.title = title
        self.trailing = trailing
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            Text(title).font(DSFont.title).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
            if !isLarge { Spacer(minLength: Spacing.sm) }
            trailing()
        }
    }
}

/// The black fade the pinned header sits on, so content scrolls under it without a hard edge.
struct WorkoutHeaderFade: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: DSColor.background, location: 0), .init(color: DSColor.background, location: 0.9),
                .init(color: DSColor.background.opacity(0), location: 1),
            ],
            startPoint: .top, endPoint: .bottom
        )
        .padding(.bottom, -Spacing.sm)
        .ignoresSafeArea(edges: .top)
    }
}

extension View {
    /// The one action pinned to the bottom of a page: clear of the fade above the tab bar, the page sinking behind it.
    func pinnedAction() -> some View {
        padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.xl)
            .padding(.bottom, Spacing.lg)
            .frame(maxWidth: .infinity)
            .background { WorkoutBottomFade() }
    }
}

/// Rows of a list cannot share one gradient, so each shows its part of a single light that falls down the whole screen:
/// neighbours always meet in the same shade.
struct LitRowGround: View {
    var body: some View {
        GeometryReader { proxy in
            LinearGradient(colors: [DSColor.surfaceTop, DSColor.surface], startPoint: .top, endPoint: .bottom)
                .frame(height: Self.reach)
                .offset(y: -proxy.frame(in: .global).minY)
        }
        .clipped()
        .accessibilityHidden(true)
    }

    /// Longer than any iPhone is tall.
    private static let reach: CGFloat = 1000
}

/// The black fade under a pinned bottom action, so the list scrolls out beneath it.
struct WorkoutBottomFade: View {
    var body: some View {
        LinearGradient(colors: [DSColor.background.opacity(0), DSColor.background], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.35))
            .ignoresSafeArea(edges: .bottom)
    }
}

extension SetType {
    /// The letter that stands for a set that is not a working set, in the reader's language.
    func letter(_ locale: Locale) -> String {
        switch self {
        case .working: ""
        case .warmup: LocalizedText.text("set.letter.warmup", locale: locale)
        case .drop: LocalizedText.text("set.letter.drop", locale: locale)
        case .failure: LocalizedText.text("set.letter.failure", locale: locale)
        }
    }
}
