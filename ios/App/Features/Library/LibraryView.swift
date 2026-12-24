import DataKit
import DesignSystem
import SwiftUI

/// Exercise library: sections (recent / favorites / all), instant search, filters, favorites and, when `onAdd` is
/// given, a multi-select mode with an "Add (n)" button.
struct LibraryView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var model: LibraryModel?
    @State private var failed = false
    @State private var showFilters = false
    @State private var creating: CustomExerciseFormModel?
    /// Non-nil switches the screen into selection mode.
    var onAdd: (([String]) -> Void)?
    /// With `onAdd`: tapping a row picks that one exercise and closes the screen (no "Add (n)" button).
    var singleSelection = false
    /// Only catalog exercises that are scored (the "similar to" picker); hides the new-exercise button.
    var catalogOnly = false

    var body: some View {
        Group {
            if let model {
                content(model)
            } else if failed {
                ErrorState(message: "library.error.load") { Task { await prepare() } }
            } else {
                LoadingState()
            }
        }
        .workoutScreen()
        .navigationTitle("library.exercises.title")
        .navigationBarTitleDisplayMode(.inline)
        .task { await prepare() }
        .screenIdentifier("library-root")
    }

    @ViewBuilder
    private func content(_ model: LibraryModel) -> some View {
        @Bindable var model = model
        Group {
            switch model.loadState {
            case .loading: LoadingState()
            case .failed: ErrorState(message: "library.error.load") { Task { await model.load() } }
            case .loaded: list(model)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            FlatSearchField(prompt: "library.search.prompt", text: $model.query, identifier: "library-search")
                .padding(.horizontal, Spacing.md)
                .padding(.bottom, Spacing.sm)
                .safeAreaInset(edge: .bottom, spacing: 0) { muscleChips(model) }
                .background(DSColor.background)
        }
        .toolbar { toolbar(model) }
        .sheet(isPresented: $showFilters) { LibraryFilterSheet(model: model) }
        .sheet(item: $creating) { form in
            CustomExerciseFormView(model: form) { saved in
                creating = nil
                model.didCreateCustom(id: saved.id.uuidString, select: onAdd != nil && !singleSelection)
            }
        }
        .onAppear {
            model.reload()
            model.languageCode = locale.language.languageCode?.identifier == "tr" ? "tr" : "en"
        }
        .onChange(of: locale) { _, new in model.languageCode = new.language.languageCode?.identifier == "tr" ? "tr" : "en" }
    }

    /// The muscles people look for first come first.
    static let chipOrder: [Muscle] = {
        let first: [Muscle] = [.chest, .lats, .shoulders, .quadriceps, .biceps, .triceps, .glutes, .hamstrings, .abdominals]
        return first + Muscle.allCases.filter { !first.contains($0) }
    }()

    /// The muscle filter within reach: one tap instead of a sheet. It is the same filter the sheet shows.
    private func muscleChips(_ model: LibraryModel) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.sm) {
                ForEach(Self.chipOrder, id: \.self) { muscle in
                    let isOn = model.filter.muscles.contains(muscle.rawValue)
                    Button {
                        Haptics.play(.selection)
                        withMotion(DSMotion.state) {
                            if isOn { model.filter.muscles.remove(muscle.rawValue) } else { model.filter.muscles.insert(muscle.rawValue) }
                        }
                    } label: {
                        Text(verbatim: muscle.localizedName(locale: locale))
                            .font(DSFont.subheadline.weight(.semibold))
                            .foregroundStyle(isOn ? DSColor.background : DSColor.textPrimary)
                            .padding(.horizontal, Spacing.md)
                            .frame(minHeight: HitTarget.minimum)
                            .background(isOn ? DSColor.textPrimary : DSColor.field, in: DSButtonShape())
                            .overlay(DSButtonShape().strokeBorder(DSColor.separator, lineWidth: isOn ? 0 : 1))
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                    .accessibilityIdentifier("library-muscle-\(muscle.rawValue)")
                }
            }
            .padding(.horizontal, Spacing.md)
        }
        .scrollIndicators(.hidden)
        .padding(.bottom, Spacing.sm)
    }

    private func list(_ model: LibraryModel) -> some View {
        List {
            if model.isEquipmentSuggestion {
                Section {
                    HStack {
                        Label("library.filter.suggestion", systemImage: "dumbbell").font(DSFont.subheadline)
                        Spacer()
                        Button("library.filter.showAll") { model.clearFilters() }.font(DSFont.subheadline.weight(.semibold))
                    }
                    .accessibilityIdentifier("library-suggestion")
                }
            }
            if model.resultCount == 0 {
                MascotState(pose: .worried, title: "library.empty.title", message: "library.empty.message")
                    .listRowBackground(Color.clear)
            }
            ForEach(model.sections) { section in
                Section {
                    ForEach(section.items) { item in
                        row(item, model: model)
                            .listRowBackground(Color.clear)
                            .listRowSeparatorTint(DSColor.separator)
                    }
                } header: {
                    Text(title(of: section.kind)).font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
                        .background(DSColor.background)
                        .listRowInsets(EdgeInsets())
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let onAdd, !singleSelection, model.selectionCount > 0 { addBar(model, onAdd: onAdd) }
        }
        .dsAnimation(DSMotion.state, value: model.selectionCount > 0)
    }

    /// Slides in with the first pick, so it never covers a row for nothing.
    private func addBar(_ model: LibraryModel, onAdd: @escaping ([String]) -> Void) -> some View {
        WorkoutActionButton("library.select.add \(model.selectionCount)") { onAdd(model.confirmSelection()) }
            .accessibilityIdentifier("library-add-button")
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.xl)
            .padding(.bottom, Spacing.sm)
            .background { WorkoutBottomFade().ignoresSafeArea(edges: .bottom) }
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    @ViewBuilder
    private func row(_ item: ExerciseListItem, model: LibraryModel) -> some View {
        if onAdd == nil {
            NavigationLink(value: WorkoutRoute.exerciseDetail(id: item.id)) { rowContent(item, model: model) }
        } else {
            rowContent(item, model: model)
                .contentShape(Rectangle())
                .onTapGesture { tap(item, model: model) }
        }
    }

    private func tap(_ item: ExerciseListItem, model: LibraryModel) {
        if singleSelection {
            onAdd?([item.id])
            dismiss()
        } else {
            model.toggleSelection(item.id)
        }
    }

    private func rowContent(_ item: ExerciseListItem, model: LibraryModel) -> some View {
        let selecting = onAdd != nil && !singleSelection
        let selected = model.isSelected(item.id)
        let favorite = model.lists.isFavorite(item.id)
        return HStack(spacing: Spacing.md) {
            if selecting {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? DSColor.accent : DSColor.textTertiary)
                    .font(DSFont.icon(.large, weight: .regular))
                    .accessibilityHidden(true)
            }
            if !typeSize.isAccessibilitySize { ExerciseThumbnail(fileName: item.thumbnailName, size: 68, radius: Radius.md) }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(verbatim: item.name(languageCode: model.languageCode))
                    .font(DSFont.body.weight(.semibold)).foregroundStyle(DSColor.textPrimary).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                HStack(spacing: Spacing.xs) {
                    let equipment = Text(equipmentKey(item.equipment)).foregroundStyle(DSColor.textTertiary)
                    if let muscle = item.primaryMuscle.flatMap(Muscle.init(rawValue:)) {
                        Text("\(Text(verbatim: muscle.localizedName(locale: locale))) · \(equipment)")
                    } else {
                        equipment
                    }
                    if item.isCustom { TagChip("library.badge.custom", style: .accent) }
                }
                .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            // Picking: name and muscle are one button that says whether it is picked; the star stays its own.
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(onAdd == nil ? [] : .isButton)
            .accessibilityAddTraits(selected ? .isSelected : [])
            Spacer(minLength: Spacing.sm)
            // While picking at the largest text the name needs its place.
            if !(selecting && typeSize.isAccessibilitySize) {
                Button {
                    model.toggleFavorite(item.id)
                } label: {
                    Image(systemName: favorite ? "star.fill" : "star")
                        .foregroundStyle(favorite ? DSColor.warning : DSColor.textTertiary)
                        .frame(minWidth: HitTarget.minimum, minHeight: HitTarget.minimum)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(favorite ? "library.favorite.remove" : "library.favorite.add")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library-row-\(item.id)")
    }

    @ToolbarContentBuilder
    private func toolbar(_ model: LibraryModel) -> some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button { showFilters = true } label: {
                Image(systemName: model.filter.isActive
                    ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            }
            .accessibilityLabel("library.filter.button")
            .accessibilityValue(model.filter.isActive ? Text(verbatim: "\(model.filter.activeCount)") : Text(verbatim: ""))
            .accessibilityIdentifier("library-filter-button")
        }
        .sharedBackgroundVisibility(.hidden)
        if model.canCreateCustom {
            ToolbarItem(placement: .topBarTrailing) {
                Button { startCreating(model) } label: { Image(systemName: "plus") }
                    .accessibilityLabel("library.custom.add")
                    .accessibilityIdentifier("library-add-custom")
            }
            .sharedBackgroundVisibility(.hidden)
        }
        if onAdd != nil {
            ToolbarItem(placement: .topBarLeading) {
                Button("library.select.cancel") { dismiss() }
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    private func startCreating(_ model: LibraryModel) {
        guard let userId = model.userId, let store = container.modelContainer else { return }
        creating = CustomExerciseFormModel(userId: userId, repository: SwiftDataCustomExerciseRepository(modelContainer: store))
    }

    private func title(of kind: LibraryModel.SectionKind) -> LocalizedStringKey {
        switch kind {
        case .recent: "library.section.recent"
        case .favorites: "library.section.favorites"
        case .popular: "library.section.popular"
        case .all: "library.section.all"
        case .results: "library.section.results"
        }
    }

    private func prepare() async {
        guard model == nil else { return }
        guard let created = await container.makeLibraryModel(catalogOnly: catalogOnly) else {
            failed = true
            return
        }
        failed = false
        model = created
        await created.load()
    }
}

/// `LocalizedStringKey` for a catalog equipment value (nil = no equipment).
func equipmentKey(_ raw: String?) -> LocalizedStringKey {
    LocalizedStringKey.dynamic("library.equipment.\(raw ?? ExerciseFilter.noEquipmentToken)")
}

struct LibraryFilterSheet: View {
    let model: LibraryModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section("library.filter.muscles") {
                    FlowChips(
                        options: LibraryView.chipOrder.map { ($0.rawValue, Text(verbatim: $0.localizedName(locale: locale))) },
                        selection: $model.filter.muscles
                    )
                    .flatFilterRow()
                }
                Section("library.filter.equipment") {
                    FlowChips(
                        options: model.availableEquipment.map { raw in
                            (raw, Text(equipmentKey(raw == ExerciseFilter.noEquipmentToken ? nil : raw)))
                        },
                        selection: $model.filter.equipment
                    )
                    .flatFilterRow()
                    if model.hasEquipmentSuggestion {
                        Button("library.filter.useMyEquipment") { model.useSuggestedEquipment() }.flatFilterRow()
                    }
                }
                Section {
                    Toggle(isOn: $model.filter.scorableOnly) {
                        VStack(alignment: .leading) {
                            Text("library.filter.scorableOnly")
                            Text("library.filter.scorableOnly.detail").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                        }
                    }
                    .flatFilterRow()
                }
            }
            .scrollContentBackground(.hidden)
            .dsGlassSurfaces(false)
            .navigationTitle("library.filter.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("library.filter.clear") { model.clearFilters() }.disabled(!model.filter.isActive)
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .topBarTrailing) { Button("library.filter.done") { dismiss() }.accessibilityIdentifier("library-filter-done") }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .flatSheet([.medium, .large])
    }
}

private extension View {
    /// Straight on the sheet: the chips are surfaces of their own.
    func flatFilterRow() -> some View {
        listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(.horizontal, Spacing.xs)
    }
}

/// Wrapping multi-select chips.
struct FlowChips: View {
    let options: [(id: String, label: Text)]
    @Binding var selection: Set<String>

    var body: some View {
        FlowLayout(spacing: Spacing.sm) {
            ForEach(options, id: \.id) { option in
                let on = selection.contains(option.id)
                Button {
                    if on { selection.remove(option.id) } else { selection.insert(option.id) }
                } label: {
                    option.label
                        .font(DSFont.subheadline.weight(.semibold))
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, Spacing.md)
                        .frame(minHeight: HitTarget.minimum)
                        .foregroundStyle(on ? DSColor.background : DSColor.textPrimary)
                        .background(on ? DSColor.textPrimary : DSColor.surfaceOverlay, in: DSButtonShape())
                        .contentShape(DSButtonShape())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.vertical, Spacing.xs)
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? 320, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(bounds.width, subviews).frames
        for (subview, frame) in zip(subviews, frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            // A name wider than the page wraps inside its chip; at its full width it pushed every chip off the screen.
            if size.width > width { size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }
        return (CGSize(width: maxX, height: y + rowHeight), frames)
    }
}
