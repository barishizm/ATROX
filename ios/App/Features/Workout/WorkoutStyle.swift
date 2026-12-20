import DesignSystem
import SwiftUI

// The Workout tab shares the Calories tab's world: a black ground lit by one soft glow, glass chrome and glass cards,
// numbers first. Its one colour is the brand blue; apricot (`highlight`) only marks what the user did (trained days,
// records). Every Workout screen goes through `workoutScreen()` so the tab reads as one place.

extension View {
    /// Black ground with the brand-blue glow, and DesignSystem cards and buttons drawn as glass.
    /// Lists keep their opaque rows (`DSColor.surface`) so long content stays calm.
    /// The ground is always black, so the content is drawn in the dark scheme even when the app runs Light; otherwise
    /// the adaptive text colours turn dark on black.
    func workoutScreen(glow: Bool = true) -> some View {
        self
            .dsGlassSurfaces()
            .scrollContentBackground(.hidden)
            .background(GlowBackdrop(tint: glow ? DSColor.accent : nil).ignoresSafeArea())
            .environment(\.colorScheme, .dark)
    }

    /// A list row on the Workout ground: the opaque surface the grouped lists use, so rows sit like the glass cards.
    func workoutListRow() -> some View {
        listRowBackground(DSColor.surface.opacity(0.82))
            .listRowSeparatorTint(DSColor.separator)
    }
}

/// Title on the left, a glass capsule of controls on the right; the Calories header's shape.
struct WorkoutHeader<Controls: View>: View {
    let title: Text
    /// Used when `title` does not fit on one line.
    let shortTitle: Text
    @ViewBuilder let controls: () -> Controls

    var body: some View {
        HStack(spacing: Spacing.sm) {
            ViewThatFits(in: .horizontal) {
                title.lineLimit(1)
                shortTitle.lineLimit(1)
                shortTitle.lineLimit(1).minimumScaleFactor(0.5)
            }
            .font(DSFont.title).foregroundStyle(DSColor.textPrimary)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.sm)
            HStack(spacing: Spacing.md) { controls() }
                .font(.title3.weight(.semibold))
                .foregroundStyle(DSColor.textPrimary)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .padding(.horizontal, Spacing.md)
                .frame(minHeight: HitTarget.minimum)
                .glassEffect(Glass.regular.tint(dsGlassDim), in: Capsule())
        }
    }
}

/// Two or three choices in a capsule with a white thumb, as on the Calories tab: glass on glass screens, flat elsewhere.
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
                Button { withAnimation(.snappy) { selection = item } } label: {
                    Text(title(item)).font(DSFont.headline).lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(selected ? DSColor.background : DSColor.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                        .background {
                            if selected { Capsule().fill(DSColor.textPrimary).matchedGeometryEffect(id: "pill", in: pill) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier(identifier(item))
            }
        }
        .padding(Spacing.xxs)
        .dsChromeSurface(Capsule())
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
    }
}

/// The one filled action of a Workout block: a brand-blue capsule.
struct WorkoutActionButton: View {
    let title: Text
    var systemImage: String?
    let action: () -> Void

    init(_ title: LocalizedStringKey, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = Text(title)
        self.systemImage = systemImage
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
                if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
                title.lineLimit(1).minimumScaleFactor(0.8)
            }
            .font(DSFont.headline).foregroundStyle(DSColor.onAccent)
            .padding(.horizontal, Spacing.lg)
            .frame(maxWidth: .infinity, minHeight: HitTarget.button)
            .background(DSColor.accentFill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle())
    }
}

/// A quiet glass capsule for the second action next to a `WorkoutActionButton`.
struct WorkoutQuietButton: View {
    let title: LocalizedStringKey
    var systemImage: String?
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.play(.light)
            action()
        } label: {
            HStack(spacing: Spacing.sm) {
                if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
                Text(title).lineLimit(1).minimumScaleFactor(0.8)
            }
            .font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            .padding(.horizontal, Spacing.lg)
            .frame(maxWidth: .infinity, minHeight: HitTarget.button)
            .glassEffect(Glass.regular.tint(dsGlassDim).interactive(), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle())
    }
}

/// Shrinks a little while pressed.
struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .dsAnimation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// A row inside a glass group that navigates: a faint wash while the finger is down, so the tap reads before the push.
struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(DSColor.textPrimary.opacity(configuration.isPressed ? 0.08 : 0))
            .dsAnimation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A figure over its label ("18" / "sets"): numbers lead, the label stays small.
struct WorkoutFigure: View {
    let value: String
    let label: LocalizedStringKey
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        VStack(alignment: alignment, spacing: Spacing.xxs) {
            Text(verbatim: value).font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                .contentTransition(.numericText())
            Text(label).font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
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

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.sm)
            trailing()
        }
    }
}

/// The black fade the pinned header sits on, so content scrolls under it without a hard edge.
struct WorkoutHeaderFade: View {
    var body: some View {
        LinearGradient(
            stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.7), location: 0.55), .init(color: .clear, location: 1)],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea(edges: .top)
    }
}

/// The black fade under a pinned bottom action, so the list scrolls out beneath it.
struct WorkoutBottomFade: View {
    var body: some View {
        LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .center)
            .ignoresSafeArea(edges: .bottom)
    }
}
