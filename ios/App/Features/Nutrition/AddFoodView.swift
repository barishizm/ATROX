import DataKit
import DesignSystem
import PhotosUI
import SwiftUI

/// The "+" of a meal: search (the default) with the most logged foods one tap away, plus camera, barcode, voice/text and more.
struct AddFoodView: View {
    let model: NutritionModel
    let consent: FoodConsentModel
    let meal: MealType
    let onClose: () -> Void

    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var query = ""
    @State private var packaged: [PackagedFood] = []
    @State private var fixes: [String: CuratedFood] = [:]
    @State private var fixing: PackagedFood?
    /// Foods that show the check mark right now (it fades back to "+" after a moment).
    @State private var added: Set<String> = []
    @State private var saveFailed = false
    /// A library photo may have to come from iCloud first.
    @State private var loadsPhoto = false
    @State private var photoFailed = false
    @State private var sheet: Sheet?
    @State private var cover: Cover?
    @State private var logged: [FoodEntryInput] = []
    /// This meal on the last day it was logged, to repeat as a whole.
    @State private var previous: (day: Date, foods: [FoodEntryInput])?
    @State private var isSearching = false
    @State private var searchFailed = false
    @FocusState private var searchFocused: Bool
    @State private var addedWhileSearching = false
    @State private var showsText = false
    @State private var showsLibrary = false
    @State private var description = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var pending: AIAction?
    /// The pending action once nothing stands in its way any more.
    @State private var resumed: AIAction?
    /// What happens once the full-screen camera has fully gone.
    @State private var afterCamera: AfterCamera?

    private enum AIAction { case camera, library, text }
    private enum AfterCamera { case close, askForPhotos }
    private struct Cover: Identifiable { let id = UUID(); let capture: FoodCaptureModel; let camera: CameraModel }
    private enum Sheet: Identifiable {
        case promo, consent, manual, account, analyze(AnalyzeLaunch), portion(FoodEntryInput)
        var id: String {
            switch self {
            case .promo: "promo"
            case .consent: "consent"
            case .account: "account"
            case .manual: "manual"
            case .analyze(let launch): "analyze-\(launch.id)"
            case .portion(let food): "portion-\(food.name)"
            }
        }
    }

    private var isPro: Bool { !FeatureGate.isLocked(.foodAnalysisUnlimited, isPro: container.purchases.isPro) }
    private var languageCode: String { locale.language.languageCode?.identifier ?? "en" }

    /// The common foods that are not in the person's own list already.
    private var foods: [CommonFood] {
        let own = Set(shownLogged.map { $0.name.lowercased() })
        return CommonFood.filter(CommonFood.all.map { food in fixes[food.id].map(food.applying) ?? food }, query: query, name: { $0.name(in: locale) })
            .filter { !own.contains($0.name(in: locale).lowercased()) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.md) {
                        // The keyboard takes half the screen; what is left belongs to the results.
                        if !searchFocused { modeTiles.dsTransition(.opacity) }
                        if loadsPhoto { ProgressView("nutrition.photo.loading").font(DSFont.footnote).frame(maxWidth: .infinity) }
                        if photoFailed { Text("nutrition.photo.failed").font(DSFont.footnote).foregroundStyle(DSColor.error) }
                        searchLayout {
                            searchField
                            if searchFocused {
                                // With something logged the way out is "Done"; "Cancel" would sound like taking it back.
                                Button(addedWhileSearching ? "nutrition.addfood.done" : "common.cancel") {
                                    if addedWhileSearching { onClose() } else { query = ""; searchFocused = false }
                                }
                                    .frame(minHeight: HitTarget.minimum).accessibilityIdentifier("add-food-search-cancel")
                                    .dsTransition(.opacity)
                            }
                        }
                        list
                    }
                    .padding(.horizontal, Spacing.md).padding(.bottom, Spacing.lg)
                }
                .scrollDismissesKeyboard(.interactively)
                .fadesIntoFooter()
                if let undo = model.undo, undo.isAddition { FoodUndoBar(undo: undo, model: model).dsTransition(.dsDock) }
                if !searchFocused {
                    PrimaryButton("nutrition.addfood.done") { onClose() }
                        .padding(Spacing.md).accessibilityIdentifier("add-food-done")
                }
            }
            .dsAnimation(DSMotion.state, value: searchFocused)
            .dsAnimation(DSMotion.move, value: model.undo?.id)
            .onChange(of: searchFocused) { addedWhileSearching = false }
            .background(DSColor.background.ignoresSafeArea())
            .task { logged = await model.loggedFoods(for: meal) }
            .task { await CameraEngine.warmUp() }
            // Looked up again when the meal is empty again: an undone repeat can be repeated.
            .task(id: model.entries(for: meal).isEmpty) { previous = await model.previousMeal(meal) }
            .task { fixes = await container.contentStore?.commonFoodOverrides() ?? [:] }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showsText) {
                TextMealView(text: $description, onAnalyze: startText)
            }
        }
        .task(id: query) { await searchPackaged() }
        .sheet(item: $sheet, onDismiss: sheetDismissed) { sheetContent($0) }
        .fullScreenCover(item: $cover, onDismiss: coverDismissed) { coverContent($0) }
        .photosPicker(isPresented: $showsLibrary, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in loadPhoto(item) }
        .onChange(of: consent.state) { _, state in consentChanged(state) }
        .onChange(of: isPro) { _, pro in if pro { subscribed() } }
        // A typed or dictated meal is not lost to a stray swipe.
        .interactiveDismissDisabled(showsText && !description.isEmpty)
        .accessibilityIdentifier("add-food")
    }

    // MARK: Header and tiles

    private var header: some View {
        ZStack {
            Text(meal.titleKey).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            HStack {
                mealRing
                Spacer()
            }
        }
        .padding(Spacing.md)
    }

    private var mealRing: some View {
        let eaten = Int(model.calories(for: meal).rounded())
        return Text(verbatim: "\(eaten)").font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary).minimumScaleFactor(0.5).lineLimit(1)
            .frame(width: 36, height: 36)
            .overlay(Circle().strokeBorder(DSColor.accent, lineWidth: 2.5))
            .padding(4).background(DSColor.surfaceRaised, in: Circle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("nutrition.addfood.calories.a11y \(eaten)"))
            .accessibilityIdentifier("add-food-ring")
    }

    private var modeTiles: some View {
        HStack(alignment: .top, spacing: Spacing.xs) {
            tile("magnifyingglass", "nutrition.addfood.search", selected: true) { searchFocused = true }
                .accessibilityIdentifier("add-food-search")
            tile("camera.fill", "nutrition.addfood.camera") { request(.camera) }.accessibilityIdentifier("add-food-camera")
            tile("barcode.viewfinder", "nutrition.addfood.barcode") { openCamera(.barcode) }.accessibilityIdentifier("add-food-barcode")
            tile("text.bubble.fill", "nutrition.addfood.voice") { request(.text) }.accessibilityIdentifier("add-food-text")
            Menu {
                Button { request(.library) } label: { Label("nutrition.add.library", systemImage: "photo") }
                Button { sheet = .manual } label: { Label("nutrition.add.manual", systemImage: "square.and.pencil") }
            } label: {
                tileLabel("ellipsis", "nutrition.addfood.more", selected: false)
            }
            .accessibilityIdentifier("add-food-more")
        }
    }

    private func tile(_ icon: String, _ title: LocalizedStringKey, selected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) { tileLabel(icon, title, selected: selected) }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func tileLabel(_ icon: String, _ title: LocalizedStringKey, selected: Bool) -> some View {
        VStack(spacing: Spacing.xs) {
            Image(systemName: icon).font(DSFont.icon(.large, weight: .regular)).foregroundStyle(selected ? DSColor.accent : DSColor.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 60)
                .dsSurface(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                .overlay {
                    if selected {
                        RoundedRectangle(cornerRadius: Radius.md, style: .continuous).fill(DSColor.accentFill.opacity(0.2))
                            .strokeBorder(DSColor.accent, lineWidth: 2)
                    }
                }
            Text(title).font(DSFont.footnote).foregroundStyle(selected ? DSColor.textPrimary : DSColor.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        // Five tiles share the width of the phone.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        .contentShape(Rectangle())
    }

    /// Beside the field at normal sizes; at the largest ones the field would have room for five letters.
    private var searchLayout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs)) : AnyLayout(HStackLayout(spacing: Spacing.sm))
    }

    private var searchField: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "magnifyingglass").foregroundStyle(DSColor.textSecondary).accessibilityHidden(true)
            TextField("nutrition.addfood.placeholder", text: $query).submitLabel(.search).autocorrectionDisabled().focused($searchFocused)
                .foregroundStyle(DSColor.textPrimary).accessibilityIdentifier("add-food-query")
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(DSColor.textTertiary)
                        .frame(width: HitTarget.minimum, height: HitTarget.minimum).contentShape(Rectangle())
                }
                .padding(.trailing, -Spacing.sm)
                .accessibilityLabel(Text("search.clear"))
            }
        }
        .padding(.horizontal, Spacing.md).frame(minHeight: HitTarget.button)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                .strokeBorder(searchFocused ? DSColor.accent : DSColor.separator, lineWidth: searchFocused ? 2 : 1)
        )
    }

    // MARK: List

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let calories = typedCalories { typedRow(calories) }
            if let previous, searchTerms.isEmpty { repeatCard(previous.day, previous.foods).padding(.bottom, Spacing.md).dsTransition(.opacity) }
            if !shownLogged.isEmpty {
                section("nutrition.addfood.logged")
                ForEach(shownLogged, id: \.name) { food in
                    loggedRow(food)
                    Divider().overlay(DSColor.separator)
                }
            }
            if !foods.isEmpty {
                section("nutrition.addfood.frequent")
                ForEach(foods) { food in
                    commonRow(food)
                    Divider().overlay(DSColor.separator)
                }
            }
            if !packaged.isEmpty {
                section("nutrition.addfood.packaged")
                ForEach(packaged) { food in
                    packagedRow(food)
                    Divider().overlay(DSColor.separator)
                }
            }
            if isSearching {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, Spacing.md)
            } else if searchFailed || (shownLogged.isEmpty && foods.isEmpty && packaged.isEmpty && searchTerms.count >= 2 && typedCalories == nil) {
                nothingFound
            }
            if saveFailed { Text("nutrition.save.failed").font(DSFont.footnote).foregroundStyle(DSColor.error).padding(.top, Spacing.sm) }
        }
    }

    private func section(_ title: LocalizedStringKey) -> some View {
        Text(title).dsLabel().padding(.vertical, Spacing.xs)
            .accessibilityAddTraits(.isHeader)
    }

    /// A few before searching, every match while searching.
    private var searchTerms: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var shownLogged: [FoodEntryInput] {
        let terms = SearchFolding.fold(searchTerms)
        guard !terms.isEmpty else { return Array(logged.prefix(6)) }
        return logged.filter { SearchFolding.fold($0.name).contains(terms) }
    }

    private var nothingFound: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(searchFailed ? "nutrition.addfood.offline" : "nutrition.addfood.none").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                .accessibilityIdentifier("add-food-none")
            if searchFailed { SecondaryButton("common.retry", systemImage: "arrow.clockwise") { Task { await searchPackaged() } } }
            // A home-made dish is in no list: the words already typed are enough for an estimate.
            if !searchFailed {
                SecondaryButton("nutrition.addfood.estimate", systemImage: "sparkles") {
                    description = searchTerms
                    request(.text)
                }
                .accessibilityIdentifier("add-food-estimate")
            }
            SecondaryButton("nutrition.add.manual", systemImage: "square.and.pencil") { sheet = .manual }
        }
        .padding(.vertical, Spacing.md)
    }

    private func loggedRow(_ food: FoodEntryInput) -> some View {
        let id = "logged-\(food.name)"
        return HStack(spacing: Spacing.sm) {
            portionButton(food.name, food: { food.again(meal: meal, eatenAt: model.moment()) }, calories: food.calories) {
                Text(verbatim: food.name).font(DSFont.body).foregroundStyle(DSColor.textPrimary).lineLimit(2)
                if let grams = food.grams, grams > 0 {
                    Text(verbatim: "\(Int(grams.rounded())) g").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
            }
            addButton(food.name, done: added.contains(id)) { quickAdd(id) { food.again(meal: meal, eatenAt: model.moment()) } }
                .accessibilityIdentifier("add-food-\(id)")
        }
        .padding(.vertical, Spacing.sm)
        .accessibilityElement(children: .contain)
    }

    private func commonRow(_ food: CommonFood) -> some View {
        let done = added.contains(food.id)
        return HStack(spacing: Spacing.sm) {
            let entry = { food.entryInput(name: food.name(in: locale), meal: meal, eatenAt: model.moment()) }
            portionButton(food.id, food: entry, calories: food.calories) {
                Text(LocalizedStringKey(food.nameKey)).font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                Text(LocalizedStringKey(food.servingKey)).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            addButton(food.name(in: locale), done: done) { quickAdd(food.id, input: entry) }
                .accessibilityIdentifier("add-food-\(food.id)")
        }
        .padding(.vertical, Spacing.sm)
        .accessibilityElement(children: .contain)
    }

    private func packagedRow(_ food: PackagedFood) -> some View {
        let id = "packaged-\(food.barcode)"
        let entry = { food.entryInput(meal: meal, eatenAt: model.moment(), source: .manual) }
        return HStack(spacing: Spacing.sm) {
            portionButton(id, food: entry, calories: food.caloriesPer100g * food.defaultGrams / 100) {
                Text(food.displayName).font(DSFont.body).foregroundStyle(DSColor.textPrimary).lineLimit(2)
                Text(verbatim: "\(Int(food.defaultGrams.rounded())) g").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            addButton(food.displayName, done: added.contains(id)) { quickAdd(id, input: entry) }
        }
        .padding(.vertical, Spacing.sm)
        .contextMenu {
            if container.isAdmin, container.contentRemote != nil {
                Button("admin.food.fix", systemImage: "wrench.and.screwdriver") { fixing = food }
            }
        }
        .sheet(item: $fixing) { food in
            if let remote = container.contentRemote {
                FoodEditorView(prefill: food, remote: remote, store: container.contentStore, lookup: container.packagedFoods) {}
            }
        }
    }

    private func addButton(_ name: String, done: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Image(systemName: "plus.circle").foregroundStyle(DSColor.accent)
                    .opacity(done ? 0 : 1).scaleEffect(done ? 0.4 : 1)
                Image(systemName: "checkmark.circle.fill").foregroundStyle(DSColor.success)
                    .opacity(done ? 1 : 0).scaleEffect(done ? 1 : 0.4)
            }
            .font(DSFont.icon(.huge, weight: .regular))
            .dsAnimation(DSMotion.celebrate, value: done)
            .frame(width: HitTarget.minimum, height: HitTarget.minimum)
        }
        .buttonStyle(.plain).allowsHitTesting(!done)
        .accessibilityLabel(Text(verbatim: "\(LocalizedText.string(done ? "nutrition.addfood.added" : "nutrition.addfood.add", locale: locale)), \(name)"))
    }

    /// The whole row but the "+" opens the amount.
    private func portionButton(
        _ id: String, food: @escaping () -> FoodEntryInput, calories: Double, @ViewBuilder title: @escaping () -> some View
    ) -> some View {
        Button { sheet = .portion(food()) } label: {
            AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                VStack(alignment: .leading, spacing: Spacing.xxs, content: title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("nutrition.addfood.kcal \(Int(calories.rounded()))").font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
            }
            .frame(minHeight: HitTarget.minimum)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("nutrition.portion.hint")
        .accessibilityIdentifier("add-food-portion-\(id)")
    }

    private var typedCalories: Int? { TypedCalories.parse(query) }

    private func typedRow(_ calories: Int) -> some View {
        Button {
            let name = LocalizedText.string("nutrition.typed.name", locale: locale)
            quickAdd("typed-\(UUID())") { FoodEntryInput(eatenAt: model.moment(), meal: meal, name: name, calories: Double(calories), source: .manual) }
            query = ""
        } label: {
            HStack(spacing: Spacing.sm) {
                Image(systemName: "bolt.fill").foregroundStyle(DSColor.accent).accessibilityHidden(true)
                Text("nutrition.typed.add \(calories)").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                Spacer(minLength: 0)
                Image(systemName: "plus.circle").font(DSFont.icon(.huge, weight: .regular)).foregroundStyle(DSColor.accent).accessibilityHidden(true)
            }
            .padding(.horizontal, Spacing.md).frame(minHeight: 60)
            .dsSurface(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier("add-food-typed")
    }

    private func repeatCard(_ day: Date, _ foods: [FoodEntryInput]) -> some View {
        let isYesterday = model.calendar.date(byAdding: .day, value: 1, to: day) == model.calendar.startOfDay(for: model.day)
        let weekday = WeekdayNames.full(model.calendar.component(.weekday, from: day), locale: locale)
        let calories = Int(foods.reduce(0) { $0 + $1.calories }.rounded())
        return Button {
            guard !added.contains("repeat") else { return }
            quickAdd("repeat", named: LocalizedText.string("nutrition.repeat.name", locale: locale)) {
                foods.map { $0.again(meal: meal, eatenAt: model.moment()) }
            }
        } label: {
            HStack(spacing: Spacing.md) {
                Image(systemName: "arrow.trianglehead.2.clockwise").font(DSFont.title).foregroundStyle(DSColor.accent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(isYesterday ? "nutrition.repeat.yesterday" : "nutrition.repeat.day \(weekday)")
                        .font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    Text(verbatim: foods.map(\.name).formatted(.list(type: .and, width: .narrow).locale(locale)))
                        .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: Spacing.sm)
                Text("nutrition.addfood.kcal \(calories)").font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
            }
            .padding(Spacing.md)
            .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("add-food-repeat")
    }

    private func quickAdd(_ id: String, input: @escaping () -> FoodEntryInput) {
        quickAdd(id) { [input()] }
    }

    private func quickAdd(_ id: String, named name: String? = nil, inputs: @escaping () -> [FoodEntryInput]) {
        guard !added.contains(id) else { return }
        saveFailed = false
        // The check shows at once; it is taken back if the save fails.
        added.insert(id)
        Task {
            let foods = inputs()
            guard await model.log(foods, named: name ?? foods.first?.name ?? "") else {
                added.remove(id)
                saveFailed = true
                Haptics.play(.error)
                return
            }
            Haptics.play(.success)
            addedWhileSearching = searchFocused
            try? await Task.sleep(for: .seconds(2.5))
            added.remove(id)
        }
    }

    private func searchPackaged() async {
        let terms = query.trimmingCharacters(in: .whitespacesAndNewlines)
        searchFailed = false
        guard terms.count >= 2, typedCalories == nil else {
            packaged = []
            isSearching = false
            return
        }
        isSearching = true
        // Typing pauses: only the last query reaches Open Food Facts.
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        let results = try? await container.packagedFoods.search(terms, languageCode: languageCode)
        guard !Task.isCancelled else { return }
        packaged = results ?? []
        searchFailed = results == nil
        isSearching = false
    }
}

// MARK: - Flows

extension AddFoodView {
    /// Photo analysis is Pro; every AI action needs the food-photo consent first.
    private func request(_ action: AIAction) {
        guard !container.isGuest else {
            sheet = .account
            return
        }
        if action != .text, !isPro {
            pending = action
            sheet = .promo
            return
        }
        guard consent.isGranted else {
            pending = action
            sheet = .consent
            return
        }
        run(action)
    }

    /// Goes on with what the paywall interrupted.
    private func subscribed() {
        guard case .promo = sheet else { return }
        resumed = pending
        sheet = nil
    }

    /// The next surface can only appear once the sheet in front of it has gone.
    private func sheetDismissed() {
        pending = nil
        guard let action = resumed else { return }
        resumed = nil
        request(action)
    }

    private func run(_ action: AIAction) {
        switch action {
        case .camera: if CameraModel.isAvailable { openCamera(.photo) } else { showsLibrary = true }
        case .library: showsLibrary = true
        case .text: showsText = true
        }
    }

    private func consentChanged(_ state: FoodConsentModel.State) {
        guard state == .granted, case .consent = sheet else { return }
        resumed = pending
        sheet = nil
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        photoItem = nil
        Task {
            photoFailed = false
            loadsPhoto = true
            defer { loadsPhoto = false }
            let capture = makeCapture(.photo)
            await capture.use(try? await item.loadTransferable(type: Data.self))
            guard !capture.photoFailed else {
                photoFailed = true
                return
            }
            // The picker may still be leaving; a cover presented in the same moment would be dropped.
            try? await Task.sleep(for: .milliseconds(450))
            cover = Cover(capture: capture, camera: CameraModel())
        }
    }

    private func openCamera(_ mode: FoodCaptureModel.Mode) {
        let camera = CameraModel()
        // Gets ready while the page slides in.
        camera.prepare()
        cover = Cover(capture: makeCapture(mode), camera: camera)
    }

    private func makeCapture(_ mode: FoodCaptureModel.Mode) -> FoodCaptureModel {
        FoodCaptureModel(
            mode: mode, meal: meal, eatenAt: { model.moment() }, service: container.coach?.food, products: container.packagedFoods,
            locale: languageCode
        )
    }

    private func coverDismissed() {
        let next = afterCamera
        afterCamera = nil
        switch next {
        case .close: onClose()
        case .askForPhotos: request(.camera)
        case nil: break
        }
    }

    private func startText() {
        let analysis = FoodAnalyzeModel(source: .text, service: container.coach?.food, locale: languageCode)
        analysis.meal = meal
        analysis.eatenAt = model.moment()
        analysis.description = description
        sheet = .analyze(AnalyzeLaunch(model: analysis))
    }

    // MARK: Presented surfaces

    @ViewBuilder
    private func sheetContent(_ sheet: Sheet) -> some View {
        switch sheet {
        case .promo:
            FoodProPromoView()
        case .portion(let food):
            PortionSheet(food: food) { portion in quickAdd("portion-\(UUID())") { portion } }
        case .account:
            AccountNeededView(pose: .eat, title: "guest.food.title", message: "guest.food.message")
        case .consent:
            FoodConsentView(model: consent) { if !consent.isGranted, !consent.failed { pending = nil; self.sheet = nil } }
        case .manual:
            // The name was typed once already, in the search or the description.
            ManualFoodView(
                editing: nil, name: showsText ? description : searchTerms, meal: meal, eatenAt: model.moment(),
                onSave: { await model.save($0) }, onClose: { self.sheet = nil }
            )
        case .analyze(let launch):
            FoodAnalyzeView(
                model: launch.model, suggestions: logged, onSave: { await model.save($0) },
                onSaved: { self.sheet = nil; onClose() },
                onManual: { self.sheet = .manual },
                onClose: { self.sheet = nil },
                onAgreeAgain: { await consent.accept() }
            )
        }
    }

    private func coverContent(_ cover: Cover) -> some View {
        FoodCaptureView(
            model: cover.capture, camera: cover.camera, suggestions: logged, onSave: { await model.save($0) }, onAgreeAgain: { await consent.accept() },
            onPhotoLocked: canTakePhotos ? nil : {
                afterCamera = .askForPhotos
                self.cover = nil
            },
            onClose: { saved in
                if saved { afterCamera = .close }
                self.cover = nil
            }
        )
    }

    private var canTakePhotos: Bool { !container.isGuest && isPro && consent.isGranted }
}
