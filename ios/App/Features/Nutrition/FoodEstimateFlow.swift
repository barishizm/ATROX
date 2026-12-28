import DataKit
import DesignSystem
import Observation
import PhotosUI
import SwiftUI

/// The ways to log food without looking it up: a photo, a barcode or a description. Attached with `foodEstimateFlow`, started
/// with `start`. Used by the "+" of a meal and by the two buttons of the diary, where the meal is guessed.
@MainActor
@Observable
final class FoodEstimateFlow {
    enum Action { case camera, library, barcode, text }

    /// What is being typed; kept when the page is closed.
    var description = ""
    fileprivate(set) var requested: Action?
    /// A library photo may have to come from iCloud first.
    fileprivate(set) var loadsPhoto = false
    fileprivate(set) var photoFailed = false
    /// One of its pages lies over the screen.
    fileprivate(set) var isPresenting = false

    func start(_ action: Action) {
        photoFailed = false
        requested = action
    }
}

extension View {
    /// - Parameter meal: nil lets the app work out which meal it is.
    func foodEstimateFlow(
        _ flow: FoodEstimateFlow, model: NutritionModel, consent: FoodConsentModel, meal: MealType?, suggestions: [FoodEntryInput],
        onSaved: @escaping () -> Void
    ) -> some View {
        modifier(FoodEstimateSurfaces(flow: flow, model: model, consent: consent, meal: meal, suggestions: suggestions, onSaved: onSaved))
    }
}

private struct FoodEstimateSurfaces: ViewModifier {
    @Bindable var flow: FoodEstimateFlow
    let model: NutritionModel
    let consent: FoodConsentModel
    let meal: MealType?
    let suggestions: [FoodEntryInput]
    let onSaved: () -> Void

    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @State private var sheet: Sheet?
    @State private var cover: Cover?
    @State private var showsLibrary = false
    @State private var photoItem: PhotosPickerItem?
    @State private var pending: FoodEstimateFlow.Action?
    /// The pending action once nothing stands in its way any more.
    @State private var resumed: FoodEstimateFlow.Action?
    /// What happens once the full-screen camera has fully gone.
    @State private var afterCamera: AfterCamera?

    private enum Sheet: Identifiable {
        case promo, consent, account, text(MealGuesser?)
        var id: String {
            switch self {
            case .promo: "promo"
            case .consent: "consent"
            case .account: "account"
            case .text: "text"
            }
        }
    }
    private enum AfterCamera { case close, askForPhotos }
    private struct Cover: Identifiable { let id = UUID(); let capture: FoodCaptureModel; let camera: CameraModel }

    private var isPro: Bool { !FeatureGate.isLocked(.foodAnalysisUnlimited, isPro: container.purchases.isPro) }
    private var languageCode: String { locale.language.languageCode?.identifier ?? "en" }
    private var canTakePhotos: Bool { !container.isGuest && isPro && consent.isGranted }

    func body(content: Content) -> some View {
        content
            .sheet(item: $sheet, onDismiss: sheetDismissed) { sheetContent($0) }
            .fullScreenCover(item: $cover, onDismiss: coverDismissed) { coverContent($0) }
            .photosPicker(isPresented: $showsLibrary, selection: $photoItem, matching: .images)
            .onChange(of: sheet != nil || cover != nil || showsLibrary) { _, isPresenting in flow.isPresenting = isPresenting }
            .onChange(of: photoItem) { _, item in loadPhoto(item) }
            .onChange(of: consent.state) { _, state in consentChanged(state) }
            .onChange(of: isPro) { _, pro in if pro { subscribed() } }
            .onChange(of: flow.requested) { _, action in
                guard let action else { return }
                flow.requested = nil
                request(action)
            }
    }

    /// A barcode is looked up without the AI. Photo analysis is Pro; every AI action needs the food-photo consent first.
    private func request(_ action: FoodEstimateFlow.Action) {
        guard action != .barcode else {
            run(action)
            return
        }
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

    private func run(_ action: FoodEstimateFlow.Action) {
        switch action {
        case .camera: if CameraModel.isAvailable { openCamera(.photo) } else { showsLibrary = true }
        case .barcode: openCamera(.barcode)
        case .library: showsLibrary = true
        case .text: Task { sheet = .text(await guesser()) }
        }
    }

    private func guesser() async -> MealGuesser? { meal == nil ? await model.mealGuesser() : nil }

    private func consentChanged(_ state: FoodConsentModel.State) {
        guard state == .granted, case .consent = sheet else { return }
        resumed = pending
        sheet = nil
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        photoItem = nil
        Task {
            flow.photoFailed = false
            flow.loadsPhoto = true
            defer { flow.loadsPhoto = false }
            let capture = await makeCapture(.photo)
            await capture.use(try? await item.loadTransferable(type: Data.self))
            guard !capture.photoFailed else {
                flow.photoFailed = true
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
        Task { cover = Cover(capture: await makeCapture(mode), camera: camera) }
    }

    private func makeCapture(_ mode: FoodCaptureModel.Mode) async -> FoodCaptureModel {
        FoodCaptureModel(
            mode: mode, meal: meal, guesser: await guesser(), knowsTime: model.isToday, eatenAt: { model.moment() }, service: container.coach?.food,
            products: container.packagedFoods, locale: languageCode
        )
    }

    /// Back on the diary the food can be taken back; the page of a meal closes with it.
    private func save(_ input: FoodEntryInput) async -> Bool {
        meal == nil ? await model.log([input], named: input.name) : await model.save(input)
    }

    private func coverDismissed() {
        let next = afterCamera
        afterCamera = nil
        switch next {
        case .close: onSaved()
        case .askForPhotos: request(.camera)
        case nil: break
        }
    }

    // MARK: Presented surfaces

    @ViewBuilder
    private func sheetContent(_ sheet: Sheet) -> some View {
        switch sheet {
        case .promo: FoodProPromoView()
        case .account: AccountNeededView(pose: .eat, title: "guest.food.title", message: "guest.food.message")
        case .consent:
            FoodConsentView(model: consent) { if !consent.isGranted, !consent.failed { pending = nil; self.sheet = nil } }
        case .text(let guesser):
            TextMealSheet(
                text: $flow.description, model: model, consent: consent, meal: meal, guesser: guesser, suggestions: suggestions, onSave: save,
                onSaved: {
                    flow.description = ""
                    self.sheet = nil
                    onSaved()
                },
                onClose: { self.sheet = nil }
            )
        }
    }

    private func coverContent(_ cover: Cover) -> some View {
        FoodCaptureView(
            model: cover.capture, camera: cover.camera, suggestions: suggestions, onSave: save,
            onAgreeAgain: { await consent.accept() },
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
}

/// The description, and over it the estimate it turns into.
private struct TextMealSheet: View {
    @Binding var text: String
    let model: NutritionModel
    let consent: FoodConsentModel
    let meal: MealType?
    let guesser: MealGuesser?
    let suggestions: [FoodEntryInput]
    let onSave: (FoodEntryInput) async -> Bool
    let onSaved: () -> Void
    let onClose: () -> Void

    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @State private var sheet: Sheet?

    private enum Sheet: Identifiable {
        case analyze(AnalyzeLaunch), manual
        var id: String {
            switch self {
            case .analyze(let launch): "analyze-\(launch.id)"
            case .manual: "manual"
            }
        }
    }

    var body: some View {
        NavigationStack {
            TextMealView(text: $text, onAnalyze: analyze)
                .toolbar { DSToolbarItem(placement: .cancellationAction) { Button("common.cancel", action: onClose) } }
        }
        // A typed or dictated meal is not lost to a stray swipe.
        .interactiveDismissDisabled(!text.isEmpty)
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .analyze(let launch):
                FoodAnalyzeView(
                    model: launch.model, suggestions: suggestions, onSave: onSave, onSaved: onSaved, onManual: { self.sheet = .manual },
                    onClose: { self.sheet = nil }, onAgreeAgain: { await consent.accept() }
                )
            case .manual:
                // The name was typed once already.
                ManualFoodView(
                    editing: nil, name: text, meal: guesser?.meal(at: model.moment(), words: text, knowsTime: model.isToday) ?? meal,
                    eatenAt: model.moment(), onSave: saveTyped, onClose: { self.sheet = nil }
                )
            }
        }
    }

    private func saveTyped(_ input: FoodEntryInput) async -> Bool {
        guard await onSave(input) else { return false }
        onSaved()
        return true
    }

    private func analyze() {
        let analysis = FoodAnalyzeModel(source: .text, service: container.coach?.food, locale: locale.language.languageCode?.identifier ?? "en")
        analysis.eatenAt = model.moment()
        analysis.description = text
        if let guesser { analysis.guess(with: guesser, knowsTime: model.isToday) } else if let meal { analysis.choose(meal) }
        sheet = .analyze(AnalyzeLaunch(model: analysis))
    }
}
