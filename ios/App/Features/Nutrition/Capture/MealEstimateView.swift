import CoachKit
import DataKit
import DesignSystem
import SwiftUI

/// From "being estimated" to "in the diary", on one page: the photo stays, the foods come in under it, each with its own
/// portion. Used by the camera and by the description.
struct MealEstimateView: View {
    @Bindable var model: FoodAnalyzeModel
    var photo: UIImage?
    let suggestions: [FoodEntryInput]
    let onSave: (FoodEntryInput) async -> Bool
    let onSaved: () -> Void
    /// Another photo, or another description.
    let onAgain: () -> Void
    let onManual: () -> Void
    /// Stores the consent again when the server does not have it although the app does.
    let onAgreeAgain: () async -> Void

    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @State private var opened: UUID?
    @State private var saving = false
    @State private var saveFailed = false
    @State private var showsPaywall = false
    @State private var addsFood = false
    @State private var correcting = false

    private var hasResult: Bool { model.phase == .result }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                if let photo { picture(photo) }
                switch model.phase {
                case .input: EmptyView()
                case .analyzing: waiting
                case .result: result
                case .failed(let error): EstimateFailure(
                    error: error, isPhoto: photo != nil, onAgain: onAgain, onRetry: retry, onManual: onManual, onPro: { showsPaywall = true },
                    onAgree: { Task { await onAgreeAgain(); retry() } }
                )
                }
            }
            .padding(Spacing.md)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .dsAnimation(DSMotion.move, value: model.phase)
        .safeAreaInset(edge: .bottom, spacing: 0) { if hasResult { dock.dsTransition(.dsDock) } }
        .background(DSColor.background.ignoresSafeArea())
        .onChange(of: model.phase) { _, phase in
            switch phase {
            case .result:
                if let error = model.correctionError {
                    Haptics.play(.warning)
                    say(EstimateFailure.texts(for: error).title)
                } else {
                    Haptics.play(.success)
                    let kcal = LocalizedText.text("nutrition.addfood.kcal \(Int(model.totals.calories.rounded()))", locale: locale)
                    AccessibilityNotification.Announcement("\(model.mealName), \(kcal)").post()
                }
            case .failed(let error):
                Haptics.play(.warning)
                say(EstimateFailure.texts(for: error).title)
            case .input, .analyzing: break
            }
        }
        // Pro lifts the limit that stopped this analysis: go on with it instead of leaving "Daily limit reached".
        .sheet(isPresented: $showsPaywall, onDismiss: { if container.purchases.isPro { retry() } }) {
            PaywallSheet(feature: .foodAnalysisUnlimited)
        }
        .sheet(isPresented: $addsFood) { MissedFoodSheet(meal: model.meal, suggestions: suggestions) { model.add($0) } }
        .sheet(isPresented: $correcting) { CorrectionSheet(model: model) { retry() } }
    }

    private func say(_ key: String) { AccessibilityNotification.Announcement(LocalizedText.string(key, locale: locale)).post() }

    private func retry() { Task { await model.analyze() } }

    // MARK: Photo and waiting

    private func picture(_ image: UIImage) -> some View {
        Image(uiImage: image).resizable().scaledToFill()
            .frame(minWidth: 0, maxWidth: .infinity).frame(height: hasResult ? 190 : 380)
            .overlay { if model.phase == .analyzing { LightSweep() } }
            .clipShape(RoundedRectangle(cornerRadius: Radius.xl, style: .continuous))
            .accessibilityElement().accessibilityLabel(Text("camera.taken.a11y"))
    }

    private var waiting: some View {
        VStack(spacing: Spacing.md) {
            HStack(spacing: Spacing.sm) {
                ProgressView()
                Text("nutrition.analyzing").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            }
            Text("nutrition.analyzing.detail").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary).multilineTextAlignment(.center)
            SecondaryButton(photo == nil ? "nutrition.error.edit" : "camera.retake", systemImage: "arrow.counterclockwise") { onAgain() }
                .accessibilityIdentifier("estimate-again")
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("food-analyzing")
    }

    // MARK: Result

    private var mealPicker: some View {
        Picker("nutrition.editor.meal", selection: $model.meal) { ForEach(MealType.allCases, id: \.self) { Text($0.titleKey).tag($0) } }
            .pickerStyle(.menu).tint(DSColor.accent).labelsHidden().padding(.leading, -Spacing.sm)
    }

    private var timePicker: some View {
        DatePicker("nutrition.editor.time", selection: $model.eatenAt, in: ...Date(), displayedComponents: [.date, .hourAndMinute]).labelsHidden()
    }

    @ViewBuilder private var result: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            TextField("nutrition.editor.name", text: $model.mealName, axis: .vertical).font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                .textLimit(TextLimit.food, $model.mealName)
                .accessibilityIdentifier("food-name-field")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.sm) { mealPicker; Spacer(minLength: 0); timePicker }
                VStack(alignment: .leading, spacing: Spacing.sm) { mealPicker; timePicker }
            }
            // Both are the system's own fields, which leave the page instead of wrapping.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        VStack(spacing: Spacing.sm) {
            ForEach(model.items) { item in
                EstimateRow(model: model, item: item, isOpen: opened == item.id) {
                    withMotion(DSMotion.move) { opened = opened == item.id ? nil : item.id }
                }
                .dsTransition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let removed = model.removed {
                HStack {
                    Text("nutrition.estimate.removed \(removed.item.name)").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary).lineLimit(1)
                    Spacer()
                    Button("workout.undo") { withMotion(DSMotion.move) { model.putBack() } }
                        .font(DSFont.headline).foregroundStyle(DSColor.accent).frame(minHeight: HitTarget.minimum)
                        .accessibilityIdentifier("estimate-put-back")
                }
                .padding(.horizontal, Spacing.sm)
            }
            Button { addsFood = true } label: {
                Label("nutrition.estimate.add", systemImage: "plus").font(DSFont.headline).foregroundStyle(DSColor.accent)
                    .frame(maxWidth: .infinity, minHeight: HitTarget.button).contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityIdentifier("estimate-add")
        }
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if let notes = model.notes { Label(notes, systemImage: "info.circle") }
            if photo != nil, model.remaining != 0 {
                Button("nutrition.estimate.correct") { correcting = true }.font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.accent)
                    .frame(minHeight: HitTarget.minimum).accessibilityIdentifier("estimate-correct")
            }
            if let error = model.correctionError {
                Label { Text(LocalizedStringKey(EstimateFailure.texts(for: error).message)) } icon: { Image(systemName: "exclamationmark.triangle") }
                    .foregroundStyle(DSColor.warning).accessibilityIdentifier("estimate-correct-failed")
                if error == .consentRequired {
                    Button("nutrition.error.consent.again") { Task { await onAgreeAgain(); retry() } }
                        .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.accent).frame(minHeight: HitTarget.minimum)
                }
            }
            if let remaining = model.remaining, let limit = model.limit { Text("nutrition.estimate.left \(remaining) \(limit)") }
            Text("nutrition.estimate.disclaimer")
        }
        .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var dock: some View {
        let totals = model.totals
        return VStack(spacing: Spacing.sm) {
            if saveFailed { Text("nutrition.save.failed").font(DSFont.footnote).foregroundStyle(DSColor.error) }
            AdaptiveRow(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    Text(Int(totals.calories.rounded()), format: .number).dsHero(.number).foregroundStyle(DSColor.textPrimary)
                        .contentTransition(.numericText(value: totals.calories)).dsAnimation(DSMotion.state, value: totals.calories)
                    Text("nutrition.unit.kcal").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                MacroLine(protein: totals.proteinG, carbs: totals.carbsG, fat: totals.fatG).font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("food-totals")
            // Fixed under the list: the words stop growing before they take its room.
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            PrimaryButton("nutrition.estimate.save", systemImage: "checkmark", isLoading: saving, action: save)
                .disabled(!model.canSave).accessibilityIdentifier("food-save")
        }
        .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
        .dockPanel()
    }

    private func save() {
        saving = true
        saveFailed = false
        Task {
            let saved = await onSave(model.makeInput())
            saving = false
            Haptics.play(saved ? .success : .error)
            if saved { onSaved() } else { saveFailed = true }
        }
    }
}

/// One food of the estimate: touch it and the ruler opens under it.
private struct EstimateRow: View {
    let model: FoodAnalyzeModel
    let item: FoodItemDetail
    let isOpen: Bool
    let onToggle: () -> Void

    var body: some View {
        VStack(spacing: Spacing.md) {
            Button(action: onToggle) {
                HStack(spacing: Spacing.sm) {
                    AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                        VStack(alignment: .leading, spacing: Spacing.xxs) {
                            Text(verbatim: item.name).font(DSFont.headline).foregroundStyle(DSColor.textPrimary).multilineTextAlignment(.leading)
                            HStack(spacing: Spacing.xs) {
                                Text(verbatim: "\(Int(item.grams.rounded())) g")
                                if model.unsure.contains(item.id) {
                                    Label("nutrition.estimate.unsure", systemImage: "questionmark.circle").foregroundStyle(DSColor.warning)
                                }
                            }
                            .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text("nutrition.addfood.kcal \(Int(item.calories.rounded()))").font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
                            .contentTransition(.numericText(value: item.calories))
                    }
                    Image(systemName: "chevron.down").font(DSFont.footnote.weight(.bold)).foregroundStyle(DSColor.textTertiary)
                        .rotationEffect(.degrees(isOpen ? 180 : 0)).accessibilityHidden(true)
                }
                .frame(minHeight: HitTarget.minimum).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("nutrition.portion.hint")
            .accessibilityIdentifier("estimate-item")
            if isOpen {
                PortionRuler(scale: model.scale(of: item.id), tick: model.tick(of: item.id)) { model.setTick($0, of: item.id) }
                HStack(spacing: Spacing.sm) {
                    TextField("nutrition.manual.name", text: Binding(get: { item.name }, set: { model.rename(item.id, to: $0) }))
                        .font(DSFont.body).padding(.horizontal, Spacing.sm).frame(minHeight: HitTarget.minimum)
                        .background(DSColor.surfaceRaised, in: DSButtonShape())
                    Button { withMotion(DSMotion.move) { model.remove(item.id) } } label: {
                        Image(systemName: "trash").foregroundStyle(DSColor.error).frame(width: HitTarget.minimum, height: HitTarget.minimum)
                            .background(DSColor.surfaceRaised, in: DSButtonShape())
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityLabel(Text("nutrition.item.remove"))
                    .accessibilityIdentifier("estimate-remove")
                }
            }
        }
        .padding(Spacing.md)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }
}

/// Light that passes over the photo while it is looked at. Still with Reduce Motion.
private struct LightSweep: View {
    @State private var passes = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            LinearGradient(colors: [.clear, DSColor.accent.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 140)
                .offset(y: passes ? proxy.size.height : -140)
                .blendMode(.plusLighter)
        }
        .opacity(reduceMotion ? 0 : 1)
        .onAppear { withMotion(DSMotion.loop(1.6)) { passes = true } }
        .accessibilityHidden(true)
    }
}

/// What went wrong and every way on: again, another photo, by hand.
private struct EstimateFailure: View {
    let error: FoodAnalyzeError
    let isPhoto: Bool
    let onAgain: () -> Void
    let onRetry: () -> Void
    let onManual: () -> Void
    let onPro: () -> Void
    let onAgree: () -> Void

    static func texts(for error: FoodAnalyzeError) -> (icon: String, title: String, message: String) {
        switch error {
        case .quotaExceeded(let limit):
            ("clock", "nutrition.error.quota.title", (limit ?? 0) > 3 ? "nutrition.error.quota.pro.message" : "nutrition.error.quota.message")
        case .rateLimited: ("hourglass", "nutrition.error.rate.title", "nutrition.error.rate.message")
        case .notFood: ("fork.knife", "nutrition.error.notfood.title", "nutrition.error.notfood.message")
        case .consentRequired: ("hand.raised", "nutrition.error.consent.title", "nutrition.error.consent.message")
        case .offline: ("wifi.slash", "nutrition.error.offline.title", "nutrition.error.offline.message")
        case .unauthorized, .unavailable, .timeout, .cancelled, .failed:
            ("exclamationmark.triangle", "nutrition.error.failed.title", "nutrition.error.failed.message")
        }
    }

    var body: some View {
        let texts = Self.texts(for: error)
        VStack(spacing: Spacing.md) {
            Image(systemName: texts.icon).font(DSFont.icon(.huge, weight: .regular)).foregroundStyle(DSColor.warning).accessibilityHidden(true)
            Text(LocalizedStringKey(texts.title)).font(DSFont.title).foregroundStyle(DSColor.textPrimary)
            Text(LocalizedStringKey(texts.message)).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            VStack(spacing: Spacing.sm) {
                switch error {
                case .quotaExceeded(let limit): if (limit ?? 0) <= 3 { PrimaryButton("paywall.seePro") { onPro() } }
                case .notFood: again(primary: true)
                case .consentRequired: PrimaryButton("nutrition.error.consent.again") { onAgree() }
                default: PrimaryButton("common.retry", systemImage: "arrow.clockwise") { onRetry() }.accessibilityIdentifier("estimate-retry")
                }
                SecondaryButton("nutrition.add.manual", systemImage: "square.and.pencil") { onManual() }.accessibilityIdentifier("estimate-manual")
                if error != .notFood { again(primary: false) }
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("food-failed")
    }

    @ViewBuilder private func again(primary: Bool) -> some View {
        let title: LocalizedStringKey = isPhoto ? "camera.retake" : "nutrition.error.edit"
        if primary {
            PrimaryButton(title, systemImage: isPhoto ? "camera.fill" : "pencil") { onAgain() }.accessibilityIdentifier("estimate-again")
        } else {
            SecondaryButton(title, systemImage: isPhoto ? "camera.fill" : "pencil") { onAgain() }.accessibilityIdentifier("estimate-again")
        }
    }
}

/// "It was yoghurt, not cream": the note goes along and the photo is looked at again.
private struct CorrectionSheet: View {
    @Bindable var model: FoodAnalyzeModel
    let onSend: () -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("nutrition.estimate.correct").font(DSFont.title).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
            HintField(text: $model.hint).focused($focused)
            Text("nutrition.estimate.correct.keeps").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let remaining = model.remaining {
                Text("nutrition.estimate.correct.cost \(remaining)").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            PrimaryButton("nutrition.estimate.correct.send", systemImage: "sparkles") {
                dismiss()
                onSend()
            }
            .disabled(model.hint.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityIdentifier("estimate-correct-send")
        }
        .padding(Spacing.lg)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(DSColor.background.ignoresSafeArea())
        .presentationDetents([.height(370), .large]).presentationDragIndicator(.visible)
        .onAppear { focused = true }
    }
}

/// What the photo cannot show.
struct HintField: View {
    @Binding var text: String

    var body: some View {
        TextField("nutrition.capture.hint.placeholder", text: $text, axis: .vertical).lineLimit(1...3)
            .font(DSFont.body).foregroundStyle(DSColor.textPrimary)
            .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm).frame(minHeight: HitTarget.button)
            .dsSurface(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
            // The server takes 200 characters.
            .onChange(of: text) { _, new in if new.count > 200 { text = String(new.prefix(200)) } }
            .accessibilityIdentifier("capture-hint")
    }
}

/// The oil, the bread, the drink beside the plate: common foods and one's own, one touch each.
private struct MissedFoodSheet: View {
    let meal: MealType
    let suggestions: [FoodEntryInput]
    let onAdd: (FoodEntryInput) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var query = ""
    @State private var isAdded = false

    private var foods: [FoodEntryInput] {
        let common = CommonFood.filter(CommonFood.all, query: query, name: { $0.name(in: locale) })
            .map { $0.entryInput(name: $0.name(in: locale), meal: meal, eatenAt: Date()) }
        let terms = SearchFolding.fold(query.trimmingCharacters(in: .whitespaces))
        let own = suggestions.filter { terms.isEmpty || SearchFolding.fold($0.name).contains(terms) }
        let names = Set(own.map { $0.name.lowercased() })
        return own + common.filter { !names.contains($0.name.lowercased()) }
    }

    var body: some View {
        NavigationStack {
            List(Array(foods.enumerated()), id: \.offset) { _, food in
                Button {
                    guard !isAdded else { return }
                    isAdded = true
                    Haptics.play(.light)
                    onAdd(food)
                    dismiss()
                } label: {
                    HStack {
                        Text(verbatim: food.name).foregroundStyle(DSColor.textPrimary)
                        Spacer()
                        Text("nutrition.addfood.kcal \(Int(food.calories.rounded()))").font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
                    }
                    .frame(minHeight: HitTarget.minimum)
                }
                .listRowBackground(DSColor.surface)
                .accessibilityIdentifier("missed-\(food.name)")
            }
            .scrollContentBackground(.hidden)
            .background(DSColor.background.ignoresSafeArea())
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("nutrition.addfood.placeholder"))
            .navigationTitle("nutrition.estimate.add")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }.sharedBackgroundVisibility(.hidden)
            }
        }
    }
}
