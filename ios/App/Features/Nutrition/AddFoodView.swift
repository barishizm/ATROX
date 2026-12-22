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
    /// Set while a full-screen cover leaves; the next surface starts only once it has fully gone.
    @State private var capturedImage: UIImage?
    @State private var scannedFood: PackagedFood?
    @State private var savedFromAnalysis = false

    private enum AIAction { case camera, library, text }
    private enum Cover: String, Identifiable { case camera, scanner; var id: String { rawValue } }
    private enum Sheet: Identifiable {
        case promo, consent, manual, account, analyze(AnalyzeLaunch)
        var id: String {
            switch self {
            case .promo: "promo"
            case .consent: "consent"
            case .account: "account"
            case .manual: "manual"
            case .analyze(let launch): "analyze-\(launch.id)"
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
                    .padding(.horizontal, Spacing.md).padding(.bottom, Spacing.md)
                }
                .scrollDismissesKeyboard(.interactively)
                if !searchFocused {
                    PrimaryButton("nutrition.addfood.done") { onClose() }
                        .padding(Spacing.md).accessibilityIdentifier("add-food-done")
                }
            }
            .dsAnimation(.easeOut(duration: 0.2), value: searchFocused)
            .onChange(of: searchFocused) { addedWhileSearching = false }
            .background(DSColor.background.ignoresSafeArea())
            .task { logged = await model.loggedFoods(for: meal) }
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
            tile("barcode.viewfinder", "nutrition.addfood.barcode") { cover = .scanner }.accessibilityIdentifier("add-food-barcode")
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
            Image(systemName: icon).font(.title2).foregroundStyle(selected ? DSColor.accent : DSColor.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 60)
                .background(selected ? DSColor.accentFill.opacity(0.25) : DSColor.surface, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                        .strokeBorder(selected ? DSColor.accent : DSColor.separator, lineWidth: selected ? 2 : 1)
                )
            Text(title).font(DSFont.caption).foregroundStyle(selected ? DSColor.textPrimary : DSColor.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
        }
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
        .background(DSColor.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                .strokeBorder(searchFocused ? DSColor.accent : DSColor.separator, lineWidth: searchFocused ? 2 : 1)
        )
    }

    // MARK: List

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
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
            } else if searchFailed || (shownLogged.isEmpty && foods.isEmpty && packaged.isEmpty && searchTerms.count >= 2) {
                nothingFound
            }
            if saveFailed { Text("nutrition.save.failed").font(DSFont.footnote).foregroundStyle(DSColor.error).padding(.top, Spacing.sm) }
        }
    }

    private func section(_ title: LocalizedStringKey) -> some View {
        Text(title).font(DSFont.overline).foregroundStyle(DSColor.textSecondary).padding(.vertical, Spacing.xs)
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
            Text(searchFailed ? "nutrition.addfood.offline" : "nutrition.addfood.none").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                .accessibilityIdentifier("add-food-none")
            if searchFailed { SecondaryButton("common.retry", systemImage: "arrow.clockwise") { Task { await searchPackaged() } } }
            SecondaryButton("nutrition.add.manual", systemImage: "square.and.pencil") { sheet = .manual }
        }
        .padding(.vertical, Spacing.md)
    }

    private func loggedRow(_ food: FoodEntryInput) -> some View {
        let id = "logged-\(food.name)"
        return HStack(spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: food.name).font(DSFont.body).foregroundStyle(DSColor.textPrimary).lineLimit(2)
                if let grams = food.grams, grams > 0 {
                    Text(verbatim: "\(Int(grams.rounded())) g").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
            }
            Spacer(minLength: Spacing.sm)
            Text("nutrition.addfood.kcal \(Int(food.calories.rounded()))").font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
            addButton(food.name, done: added.contains(id)) { quickAdd(id) { food.again(meal: meal, eatenAt: model.moment()) } }
                .accessibilityIdentifier("add-food-\(id)")
        }
        .padding(.vertical, Spacing.sm)
        .accessibilityElement(children: .contain)
    }

    private func commonRow(_ food: CommonFood) -> some View {
        let done = added.contains(food.id)
        return HStack(spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(LocalizedStringKey(food.nameKey)).font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                Text(LocalizedStringKey(food.servingKey)).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            Spacer(minLength: Spacing.sm)
            Text("nutrition.addfood.kcal \(Int(food.calories.rounded()))").font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
            addButton(food.name(in: locale), done: done) {
                quickAdd(food.id) { food.entryInput(name: food.name(in: locale), meal: meal, eatenAt: model.moment()) }
            }
                .accessibilityIdentifier("add-food-\(food.id)")
        }
        .padding(.vertical, Spacing.sm)
        .accessibilityElement(children: .contain)
    }

    private func packagedRow(_ food: PackagedFood) -> some View {
        HStack(spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(food.displayName).font(DSFont.body).foregroundStyle(DSColor.textPrimary).lineLimit(2)
                Text(verbatim: "\(Int(food.defaultGrams.rounded())) g").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            Spacer(minLength: Spacing.sm)
            Text("nutrition.addfood.kcal \(Int((food.caloriesPer100g * food.defaultGrams / 100).rounded()))")
                .font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
            addButton(food.displayName, done: false) { openEditor(for: food, source: .search) }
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
            .font(.system(size: 30, weight: .regular))
            .dsAnimation(.spring(duration: 0.35, bounce: 0.4), value: done)
            .frame(width: HitTarget.minimum, height: HitTarget.minimum)
        }
        .buttonStyle(.plain).allowsHitTesting(!done)
        .accessibilityLabel(Text(verbatim: "\(LocalizedText.string(done ? "nutrition.addfood.added" : "nutrition.addfood.add", locale: locale)), \(name)"))
    }

    private func quickAdd(_ id: String, input: @escaping () -> FoodEntryInput) {
        guard !added.contains(id) else { return }
        saveFailed = false
        // The check shows at once; it is taken back if the save fails.
        added.insert(id)
        Task {
            guard await model.save(input()) else {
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
        guard terms.count >= 2 else {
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
        case .camera: if CameraPicker.isAvailable { cover = .camera } else { showsLibrary = true }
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
            guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                photoFailed = true
                return
            }
            // The picker is still leaving; a sheet presented in the same moment would be dropped.
            try? await Task.sleep(for: .milliseconds(450))
            startPhoto(image)
        }
    }

    private func coverDismissed() {
        if let image = capturedImage {
            capturedImage = nil
            startPhoto(image)
        } else if let food = scannedFood {
            scannedFood = nil
            openEditor(for: food, source: .barcode)
        }
    }

    private func startPhoto(_ image: UIImage) {
        Task {
            // Downsizing a camera original blocks for a moment; keep the main thread free while it runs.
            let prepared = await Task.detached(priority: .userInitiated) { FoodImage.prepare(image) }.value
            guard let prepared else {
                photoFailed = true
                return
            }
            sheet = .analyze(makeLaunch(source: .photo(jpeg: prepared.jpeg, thumbnail: prepared.thumbnail)))
        }
    }

    private func startText() {
        let launch = makeLaunch(source: .text)
        launch.model.description = description
        sheet = .analyze(launch)
    }

    private func openEditor(for food: PackagedFood, source: FoodAnalyzeModel.Source) {
        let analysis = FoodAnalyzeModel(food: food, source: source)
        analysis.meal = meal
        analysis.eatenAt = model.moment()
        sheet = .analyze(AnalyzeLaunch(model: analysis))
    }

    private func makeLaunch(source: FoodAnalyzeModel.Source) -> AnalyzeLaunch {
        let analysis = FoodAnalyzeModel(source: source, service: container.coach?.food, locale: languageCode)
        analysis.meal = meal
        analysis.eatenAt = model.moment()
        return AnalyzeLaunch(model: analysis)
    }

    // MARK: Presented surfaces

    @ViewBuilder
    private func sheetContent(_ sheet: Sheet) -> some View {
        switch sheet {
        case .promo:
            FoodProPromoView()
        case .account:
            AccountNeededView(systemImage: "text.viewfinder", title: "guest.food.title", message: "guest.food.message")
        case .consent:
            FoodConsentView(model: consent) { if !consent.isGranted, !consent.failed { pending = nil; self.sheet = nil } }
        case .manual:
            ManualFoodView(editing: nil, meal: meal, eatenAt: model.moment(), onSave: { await model.save($0) }, onClose: { self.sheet = nil })
        case .analyze(let launch):
            FoodAnalyzeView(
                model: launch.model,
                onSave: { input in
                    let saved = await model.save(input)
                    if saved { savedFromAnalysis = true }
                    return saved
                },
                onClose: {
                    self.sheet = nil
                    if savedFromAnalysis { savedFromAnalysis = false; onClose() }
                },
                onAgreeAgain: { await consent.accept() }
            )
            .onChange(of: launch.model.remaining) { _, left in if let left { model.analysesLeft = left } }
        }
    }

    @ViewBuilder
    private func coverContent(_ cover: Cover) -> some View {
        switch cover {
        case .camera:
            CameraPicker { image in
                capturedImage = image
                self.cover = nil
            }
            .ignoresSafeArea()
        case .scanner:
            ScanBarcodeView(
                service: container.packagedFoods,
                onFound: { food in
                    scannedFood = food
                    self.cover = nil
                },
                onClose: { self.cover = nil }
            )
        }
    }
}
