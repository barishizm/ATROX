import DataKit
import DesignSystem
import PhotosUI
import SwiftUI

/// The food camera: photo and barcode in one place, and everything up to "saved" without leaving it.
struct FoodCaptureView: View {
    @Bindable var model: FoodCaptureModel
    /// Made with the page's model, so it can get ready while the page is still opening.
    let camera: CameraModel
    let suggestions: [FoodEntryInput]
    let onSave: (FoodEntryInput) async -> Bool
    let onAgreeAgain: () async -> Void
    /// Nil: photos can be taken. Otherwise what stands in the way is asked first (Pro, consent, account).
    let onPhotoLocked: (() -> Void)?
    /// `true` once something was saved.
    let onClose: (Bool) -> Void

    /// Not for a photo from the library, until the person wants to take one.
    @State private var needsCamera = false
    @State private var libraryItem: PhotosPickerItem?
    @State private var loadsLibrary = false
    @State private var flash = false
    @State private var editsHint = false
    @State private var typesCode = false
    @State private var typedCode = ""
    /// A number was typed: its answer stays until the person wants to scan again, whatever lies in front of the lens.
    @State private var restsForTyped = false
    @State private var portion: Int?
    @State private var saving = false
    @State private var saveFailed = false
    @State private var typesByHand = false
    @Environment(\.locale) private var locale
    @Environment(\.isWide) private var isWide

    var body: some View {
        ZStack {
            switch model.stage {
            case .live: live.transition(.opacity)
            case .doubt(let photo): doubt(photo).transition(.opacity)
            case .estimate(let photo, let estimate): self.estimate(photo, estimate).transition(.opacity)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .barsOnPhoto(true)
        .task(id: needsCamera) { if needsCamera { await camera.run() } }
        .onAppear {
            needsCamera = needsCamera || model.isLive
            model.appeared()
        }
        .onDisappear {
            camera.stop()
            model.leave()
        }
        .onChange(of: model.isLive) { _, isLive in
            // The lens rests while a photo is looked at.
            guard isLive else { return camera.stop() }
            guard needsCamera else { return needsCamera = true }
            Task {
                await camera.start()
                camera.readCodes(wantsCodes)
            }
        }
        .onChange(of: camera.state) { _, state in if state == .running { camera.readCodes(wantsCodes) } }
        .onChange(of: model.mode) {
            model.forgetProduct()
            restsForTyped = false
            camera.readCodes(wantsCodes)
        }
        // Another package in view is not what the person is typing.
        .onChange(of: typesCode) { camera.readCodes(wantsCodes) }
        .onChange(of: camera.code?.reading) { if let code = camera.code { model.read(code.value) } }
        .onChange(of: model.product) { _, product in productChanged(product) }
        .onChange(of: libraryItem) { _, item in load(item) }
        .sheet(isPresented: $typesByHand) { manualSheet }
        .alert("nutrition.capture.code.type", isPresented: $typesCode) {
            TextField("nutrition.barcode.number", text: $typedCode).keyboardType(.numberPad)
            Button("nutrition.barcode.find") {
                restsForTyped = true
                camera.readCodes(false)
                let wasMistyped = model.product == .mistyped
                model.type(typedCode)
                // The same answer twice changes nothing on the page; it is still an answer.
                if wasMistyped, model.product == .mistyped { warn("nutrition.barcode.mistyped") }
            }
            Button("common.cancel", role: .cancel) {}
        }
        .screenIdentifier("food-capture")
    }

    /// Not behind the field for a number, and not while the answer to one is read.
    private var wantsCodes: Bool { model.mode == .barcode && !typesCode && !restsForTyped }

    private func withFade(_ change: @escaping () -> Void) { withMotion(DSMotion.move, change) }

    // MARK: Live

    private var live: some View {
        VStack(spacing: Spacing.sm) {
            HStack {
                CameraButton(systemImage: "xmark", label: "nutrition.camera.close") { onClose(false) }.accessibilityIdentifier("capture-close")
                Spacer()
                mealTitle
                Spacer()
                CameraButton(systemImage: "flashlight.on.fill", label: "nutrition.scan.torch", isOn: camera.torchOn) { camera.toggleTorch() }
                    .opacity(camera.traits.hasTorch ? 1 : 0).disabled(!camera.traits.hasTorch)
            }
            // Beside the picture on the open iPhone Duo: below it a product found would push the page off the screen.
            let layout = isWide ? AnyLayout(HStackLayout(spacing: Spacing.lg)) : AnyLayout(VStackLayout(spacing: Spacing.sm))
            layout {
                viewfinder
                VStack(spacing: Spacing.sm) {
                    if isWide || model.mode == .photo { Spacer(minLength: 0) }
                    message
                    if model.mode == .barcode { barcodeControls } else { photoControls }
                    if isWide { Spacer(minLength: 0) }
                    modes
                }
                .frame(maxWidth: isWide ? 400 : nil)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // The page cannot scroll: words larger than this take the room of the picture.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.xs)
    }

    /// The meal it goes to. Guessed, it can be corrected here: a scanned product is logged without another page.
    @ViewBuilder private var mealTitle: some View {
        if model.guessesMeal {
            Menu {
                Picker("nutrition.editor.meal", selection: Binding(get: { model.meal }, set: { model.choose($0) })) {
                    ForEach(MealType.allCases, id: \.self) { Text($0.titleKey).tag($0) }
                }
            } label: {
                HStack(spacing: Spacing.xs) {
                    Text(model.meal.titleKey).font(DSFont.headline)
                    Image(systemName: "chevron.up.chevron.down").font(DSFont.icon(.tiny)).accessibilityHidden(true)
                }
                .foregroundStyle(.white).frame(minHeight: HitTarget.minimum).contentShape(Rectangle())
            }
            .accessibilityIdentifier("capture-meal")
        } else {
            Text(model.meal.titleKey).font(DSFont.headline).foregroundStyle(.white)
        }
    }

    private var viewfinder: some View {
        ViewfinderShape(isFree: model.mode == .barcode) { picture }.layoutPriority(model.mode == .barcode ? -1 : 1)
    }

    private var picture: some View {
        CameraViewfinder(camera: camera)
            .overlay {
                // Without a picture there is nothing to aim at, and the message stands in its place.
                if camera.state == .running || camera.state == .starting {
                    AimFrame(isBarcode: model.mode == .barcode, isFound: isFound).dsAnimation(DSMotion.move, value: model.mode)
                }
            }
            .overlay(alignment: .bottom) { if camera.state == .running, !isFound { CameraZoomBar(camera: camera).padding(.bottom, Spacing.sm) } }
            .overlay { Color.white.opacity(flash ? 0.9 : 0).allowsHitTesting(false) }
            .clipShape(RoundedRectangle(cornerRadius: Radius.xl, style: .continuous))
    }

    private var isFound: Bool { if case .found = model.product { true } else { false } }

    @ViewBuilder private var message: some View {
        if loadsLibrary {
            ProgressView("nutrition.photo.loading").foregroundStyle(.white).font(DSFont.footnote)
        } else if model.photoFailed {
            Text("camera.capture.failed").font(DSFont.subheadline).foregroundStyle(DSColor.warning)
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("capture-failed")
        } else if model.mode == .photo, editsHint || !model.hint.isEmpty {
            HintField(text: $model.hint)
        } else if model.mode == .photo {
            Text("nutrition.capture.sends").font(DSFont.footnote).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var photoControls: some View {
        HStack {
            PhotosPicker(selection: $libraryItem, matching: .images, preferredItemEncoding: .compatible) {
                PhotoLibraryGlyph()
                }
                .buttonStyle(.plain).accessibilityLabel(Text("nutrition.add.library")).accessibilityIdentifier("capture-library")
            Spacer()
            CameraShutter(isBusy: camera.isCapturing || loadsLibrary, label: "nutrition.camera.shutter") { Task { await shoot() } }
                .disabled(camera.state != .running).opacity(camera.state == .running ? 1 : 0.4)
                .accessibilityIdentifier("capture-shutter")
            Spacer()
            CameraButton(systemImage: "text.bubble", label: "nutrition.capture.hint", isOn: !model.hint.isEmpty) { withFade { editsHint.toggle() } }
                .accessibilityIdentifier("capture-hint-toggle")
        }
    }

    private var modes: some View {
        HStack(spacing: Spacing.xs) {
            mode(.photo, "nutrition.capture.mode.photo", "camera.fill")
            mode(.barcode, "nutrition.addfood.barcode", "barcode.viewfinder")
        }
        .padding(Spacing.xs)
        .background(DSColor.surface, in: DSButtonShape())
    }

    private func mode(_ mode: FoodCaptureModel.Mode, _ title: LocalizedStringKey, _ icon: String) -> some View {
        let isOn = model.mode == mode
        return Button {
            guard !isOn else { return }
            if mode == .photo, let onPhotoLocked { return onPhotoLocked() }
            Haptics.play(.selection)
            withFade { model.mode = mode }
        } label: {
            // Large text leaves no room for the picture beside the word.
            ViewThatFits(in: .horizontal) {
                Label(title, systemImage: icon)
                Text(title)
            }
            .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(isOn ? DSColor.onGlass : DSColor.textSecondary)
            .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
            .background { if isOn { PickerThumb() } }
            .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(mode == .photo ? "capture-mode-photo" : "capture-mode-barcode")
    }

    private func shoot() async {
        Haptics.play(.medium)
        flash = true
        withMotion(DSMotion.move) { flash = false }
        await use(await camera.capture())
    }

    private func use(_ data: Data?) async {
        await model.use(data)
        if model.photoFailed { Haptics.play(.error) }
    }

    private func load(_ item: PhotosPickerItem?) {
        guard let item else { return }
        libraryItem = nil
        Task {
            loadsLibrary = true
            let data = try? await item.loadTransferable(type: Data.self)
            loadsLibrary = false
            await use(data)
        }
    }

    // MARK: Barcode

    @ViewBuilder private var barcodeControls: some View {
        Group {
            switch model.product {
            case .none:
                VStack(spacing: Spacing.xs) {
                    Text("nutrition.scan.hint").font(DSFont.subheadline).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
                    typeButton
                }
            case .looking:
                HStack(spacing: Spacing.sm) {
                    ProgressView().foregroundStyle(.white)
                    Text("nutrition.capture.looking").font(DSFont.subheadline).foregroundStyle(.white)
                }
                .frame(minHeight: HitTarget.button)
            case .found(let food): productCard(food)
            case .missing:
                VStack(spacing: Spacing.sm) {
                    Text("nutrition.barcode.notfound").font(DSFont.subheadline).foregroundStyle(DSColor.warning).multilineTextAlignment(.center)
                    SecondaryButton("nutrition.add.manual", systemImage: "square.and.pencil") { typesByHand = true }.accessibilityIdentifier("capture-manual")
                    typeButton
                }
            case .mistyped:
                VStack(spacing: Spacing.xs) {
                    Text("nutrition.barcode.mistyped").font(DSFont.subheadline).foregroundStyle(DSColor.warning).multilineTextAlignment(.center)
                        .accessibilityIdentifier("capture-mistyped")
                    typeButton
                }
            case .failed(let code):
                VStack(spacing: Spacing.sm) {
                    Text("nutrition.barcode.error").font(DSFont.subheadline).foregroundStyle(DSColor.warning).multilineTextAlignment(.center)
                    SecondaryButton("common.retry", systemImage: "arrow.clockwise") { model.read(code) }.accessibilityIdentifier("capture-retry")
                    typeButton
                }
            }
        }
        .frame(maxWidth: .infinity)
        .dsAnimation(DSMotion.move, value: model.product)
    }

    private var typeButton: some View {
        HStack(spacing: Spacing.lg) {
            Button("nutrition.capture.code.type") { typesCode = true }.accessibilityIdentifier("capture-type-code")
            if restsForTyped {
                other
            }
        }
        .buttonStyle(.dsGlass(.clear, size: .compact))
    }

    private var other: some View {
        Button("nutrition.capture.other") { scanAgain() }.accessibilityIdentifier("capture-other")
    }

    private func addMore(_ entry: FoodEntryInput) -> some View {
        Button("nutrition.capture.add.more") { Task { await save(entry, closes: false) } }
            .lineLimit(1).minimumScaleFactor(0.75).frame(minHeight: HitTarget.minimum)
            .accessibilityIdentifier("capture-add-more")
    }

    private func scanAgain() {
        restsForTyped = false
        model.forgetProduct()
        camera.readCodes(true)
    }

    private func productCard(_ food: PackagedFood) -> some View {
        let scale = PortionScale(grams: food.defaultGrams)
        let tick = portion ?? scale.start
        let entry = model.entry(for: food, tick: tick)
        return VStack(spacing: Spacing.md) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: food.displayName).font(DSFont.headline).foregroundStyle(DSColor.textPrimary).lineLimit(2)
                    MacroLine(protein: entry.proteinG, carbs: entry.carbsG, fat: entry.fatG).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
                Spacer(minLength: Spacing.sm)
                Text("nutrition.addfood.kcal \(Int(entry.calories.rounded()))").font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                    .contentTransition(.numericText(value: entry.calories)).dsAnimation(DSMotion.press, value: tick)
                    .accessibilityIdentifier("capture-product-kcal")
            }
            PortionRuler(scale: scale, tick: tick) { portion = $0 }
            if saveFailed { Text("nutrition.save.failed").font(DSFont.footnote).foregroundStyle(DSColor.error) }
            PrimaryButton("nutrition.addfood.add", systemImage: "plus", isLoading: saving) { Task { await save(entry, closes: true) } }
                .accessibilityIdentifier("capture-add")
            ViewThatFits(in: .horizontal) {
                HStack {
                    addMore(entry)
                    Spacer()
                    other
                }
                VStack(spacing: 0) {
                    addMore(entry)
                    other
                }
            }
            .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.accent)
        }
        .padding(Spacing.md)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .dsTransition(.move(edge: .bottom).combined(with: .opacity))
        .disabled(saving)
    }

    private func productChanged(_ product: FoodCaptureModel.Product) {
        switch product {
        case .found(let food):
            portion = nil
            saveFailed = false
            Haptics.play(.success)
            let entry = model.entry(for: food, tick: PortionScale(grams: food.defaultGrams).start)
            say("\(food.displayName), \(LocalizedText.text("nutrition.addfood.kcal \(Int(entry.calories.rounded()))", locale: locale))")
        case .missing: warn("nutrition.barcode.notfound")
        case .mistyped: warn("nutrition.barcode.mistyped")
        case .failed: warn("nutrition.barcode.error")
        case .none, .looking: break
        }
    }

    private func warn(_ key: String) {
        Haptics.play(.warning)
        say(LocalizedText.string(key, locale: locale))
    }

    /// What the eye sees change is said to who listens.
    private func say(_ text: String) { AccessibilityNotification.Announcement(text).post() }

    private func save(_ entry: FoodEntryInput, closes: Bool) async {
        saving = true
        let saved = await onSave(entry)
        saving = false
        saveFailed = !saved
        Haptics.play(saved ? .success : .error)
        guard saved else { return }
        if closes { onClose(true) } else { scanAgain() }
    }

    // MARK: After the photo

    private func doubt(_ photo: FoodCaptureModel.Photo) -> some View {
        VStack(spacing: Spacing.md) {
            Image(uiImage: photo.image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: Radius.xl, style: .continuous))
                .accessibilityLabel(Text("camera.taken.a11y"))
            Text(photo.problem == .dark ? "nutrition.capture.dark" : "nutrition.capture.blurred")
                .font(DSFont.headline).foregroundStyle(.white).multilineTextAlignment(.center)
            Spacer(minLength: 0)
            PrimaryButton("camera.retake", systemImage: "camera.fill") { withFade { model.retake() } }.accessibilityIdentifier("capture-retake")
            SecondaryButton("nutrition.capture.anyway") { withFade { model.send(photo) } }.accessibilityIdentifier("capture-anyway")
        }
        .padding(Spacing.md)
    }

    private func estimate(_ photo: FoodCaptureModel.Photo, _ estimate: FoodAnalyzeModel) -> some View {
        VStack(spacing: 0) {
            HStack {
                CameraButton(systemImage: "xmark", label: "common.cancel") { onClose(false) }.accessibilityIdentifier("capture-close")
                Spacer()
            }
            .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.xs)
            MealEstimateView(
                model: estimate, photo: photo.image, suggestions: suggestions, onSave: onSave, onSaved: { onClose(true) },
                onAgain: { withFade { model.retake() } }, onManual: { typesByHand = true }, onAgreeAgain: onAgreeAgain
            )
        }
        .background(DSColor.background.ignoresSafeArea())
    }

    /// The photo stays with a meal that is typed in after all.
    private var manualSheet: some View {
        ManualFoodView(
            meal: model.meal, eatenAt: model.eatenAt(),
            onSave: { input in
                var input = input
                if case .estimate(let photo, _) = model.stage { input.thumbnail = photo.prepared.thumbnail }
                guard await onSave(input) else { return false }
                onClose(true)
                return true
            },
            onClose: { typesByHand = false }
        )
    }
}

/// A photo shows exactly what it will contain; a barcode only needs the width, so the picture gives its height away.
/// A layout and not an `if`: with one, changing the mode threw the camera's picture away and made another.
struct ViewfinderShape: Layout {
    let isFree: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        Self.size(isFree: isFree, width: proposal.width ?? 300, height: proposal.height)
    }

    static func size(isFree: Bool, width: CGFloat, height: CGFloat?) -> CGSize {
        if isFree { return CGSize(width: width, height: max(height ?? 0, 130)) }
        let fitting = min(width, (height ?? .infinity) * 3 / 4)
        return CGSize(width: fitting, height: fitting * 4 / 3)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// Four corners around the plate that draw together into a barcode's shape.
private struct AimFrame: View {
    let isBarcode: Bool
    let isFound: Bool

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width * (isBarcode ? 0.8 : 0.86)
            let height = isBarcode ? min(width * 0.5, proxy.size.height * 0.78) : proxy.size.height * 0.72
            Corners()
                .stroke(.white.opacity(isFound ? 1 : 0.7), style: .init(lineWidth: isFound ? 8 : 4, lineCap: .round, lineJoin: .round))
                .frame(width: width, height: height)
                .position(x: proxy.size.width / 2, y: proxy.size.height * (isBarcode ? 0.45 : 0.46))
        }
        .dsAnimation(DSMotion.state, value: isFound)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct Corners: Shape {
        func path(in rect: CGRect) -> Path {
            let arm: CGFloat = 26, radius: CGFloat = 18
            var path = Path()
            for (x, y) in [(rect.minX, rect.minY), (rect.maxX, rect.minY), (rect.maxX, rect.maxY), (rect.minX, rect.maxY)] {
                let inX: CGFloat = x == rect.minX ? 1 : -1, inY: CGFloat = y == rect.minY ? 1 : -1
                path.move(to: CGPoint(x: x, y: y + inY * (radius + arm)))
                path.addLine(to: CGPoint(x: x, y: y + inY * radius))
                path.addQuadCurve(to: CGPoint(x: x + inX * radius, y: y), control: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: x + inX * (radius + arm), y: y))
            }
            return path
        }
    }
}
