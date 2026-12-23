import CoachKit
import DataKit
import Testing
import UIKit

@testable import ATROX

struct ViewfinderShapeTests {
    /// The same view keeps both shapes: a picture is 3:4 and never taller than its place, a barcode takes all of it.
    @Test func thePictureKeepsItsShapeAndTheBarcodeFillsThePlace() {
        #expect(ViewfinderShape.size(isFree: false, width: 390, height: nil) == CGSize(width: 390, height: 520))
        #expect(ViewfinderShape.size(isFree: false, width: 390, height: 300) == CGSize(width: 225, height: 300))
        #expect(ViewfinderShape.size(isFree: true, width: 390, height: 300) == CGSize(width: 390, height: 300))
        #expect(ViewfinderShape.size(isFree: true, width: 390, height: 40).height == 130)
    }
}

struct FoodImageTests {
    private func photo(width: CGFloat, height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    @Test func prepareDownsizesTheUploadAndTheThumbnail() throws {
        let prepared = try #require(FoodImage.prepare(photo(width: 4032, height: 3024)))
        #expect(prepared.jpeg.count <= FoodImage.maxBytes)
        let upload = try #require(UIImage(data: prepared.jpeg))
        #expect(max(upload.size.width, upload.size.height) == 1024)
        let thumbnail = try #require(prepared.thumbnail.flatMap(UIImage.init(data:)))
        #expect(max(thumbnail.size.width, thumbnail.size.height) == 200)
    }

    @Test func smallPhotosAreNotEnlarged() throws {
        let prepared = try #require(FoodImage.prepare(photo(width: 600, height: 400)))
        let upload = try #require(UIImage(data: prepared.jpeg))
        #expect(upload.size == CGSize(width: 600, height: 400))
    }
}

/// Pictures drawn for the tests: a chessboard is sharp, a soft gradient is not, a black one is dark.
private enum Drawn {
    static func image(_ draw: @escaping (CGContext, CGRect) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let rect = CGRect(x: 0, y: 0, width: 800, height: 600)
        return UIGraphicsImageRenderer(size: rect.size, format: format).image { draw($0.cgContext, rect) }
    }

    static let sharp = image { context, rect in
        UIColor.orange.setFill()
        context.fill(rect)
        UIColor.black.setFill()
        for x in 0..<20 { for y in 0..<15 where (x + y).isMultiple(of: 2) { context.fill(CGRect(x: x * 40, y: y * 40, width: 40, height: 40)) } }
    }
    static let blurred = image { context, rect in
        let colors = [UIColor.white.cgColor, UIColor.darkGray.cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) else { return }
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: rect.maxX, y: rect.maxY), options: [])
    }
    static let dark = image { context, rect in
        UIColor(white: 0.02, alpha: 1).setFill()
        context.fill(rect)
    }

    static func data(_ image: UIImage) -> Data { image.jpegData(compressionQuality: 0.9) ?? Data() }
}

struct PhotoCheckTests {
    @Test func onlyAUselessPhotoIsStopped() throws {
        #expect(PhotoCheck.problem(in: try #require(Drawn.sharp.cgImage)) == nil)
        #expect(PhotoCheck.problem(in: try #require(Drawn.blurred.cgImage)) == .blurred)
        #expect(PhotoCheck.problem(in: try #require(Drawn.dark.cgImage)) == .dark)
    }

    @Test func aPhotoIsReadAtTheSizeThatIsNeeded() throws {
        let image = try #require(FoodImage.decode(Drawn.data(Drawn.sharp), maxDimension: 400))
        #expect(image.size == CGSize(width: 400, height: 300))
        #expect(FoodImage.decode(Data([1, 2, 3]), maxDimension: 400) == nil)
    }
}

struct ProductCodeTests {
    @Test func aMisreadDigitIsNoProduct() {
        #expect(ProductCode.normalized("4006381333931") == "4006381333931")
        #expect(ProductCode.normalized("4006 3813 3393 1") == "4006381333931")
        #expect(ProductCode.normalized("4006381333932") == nil)
        #expect(ProductCode.normalized("96385074") == "96385074", "EAN-8")
        #expect(ProductCode.normalized("036000291452") == "036000291452", "UPC-A")
        #expect(ProductCode.normalized("https://example.com") == nil)
    }

    /// The narrow code of small American packages; the product is listed under the long one.
    @Test func aShortCodeIsWrittenOut() {
        #expect(ProductCode.normalized("04963406", isShort: true) == "049000006346")
        #expect(ProductCode.normalized("04963406") == "049000006346", "typed in")
        #expect(ProductCode.normalized("04963407", isShort: true) == nil)
        #expect(ProductCode.normalized("96385074") == "96385074", "an EAN-8 stays one")
    }

    @Test func aCodeCountsOnceItWasReadTwice() {
        var steady = SteadyCode()
        #expect(steady.read("4006381333931") == nil)
        #expect(steady.read("4006381333931") == "4006381333931")
        #expect(steady.read("4006381333931") == nil, "once per product")
        #expect(steady.read("96385074") == nil)
    }
}

/// Counts what is asked and answers what the test wants.
private actor Kitchen: FoodAnalyzeService, PackagedFoodService {
    private(set) var analyses: [FoodAnalyzeInput] = []
    private(set) var lookups: [String] = []
    private var isOffline = false

    func setOffline(_ offline: Bool) { isOffline = offline }

    func analyze(_ input: FoodAnalyzeInput, locale: String) async throws -> FoodAnalysis {
        analyses.append(input)
        return FoodAnalysis(
            mealName: "Rice", items: [FoodAnalysisItem(name: "Rice", grams: 200, calories: 260, proteinG: 5, carbsG: 56, fatG: 0.5)],
            remaining: 2, limit: 3
        )
    }

    func product(barcode: String) async throws -> PackagedFood? {
        lookups.append(barcode)
        if isOffline { throw URLError(.notConnectedToInternet) }
        guard barcode == "4006381333931" else { return nil }
        return PackagedFood(
            barcode: barcode, name: "Granola", caloriesPer100g: 450, proteinPer100g: 10, carbsPer100g: 62, fatPer100g: 17, servingGrams: 45
        )
    }

    func search(_ query: String, languageCode: String) async throws -> [PackagedFood] { [] }
}

@MainActor
@Suite struct FoodCaptureModelTests {
    private let kitchen = Kitchen()

    private func make(_ mode: FoodCaptureModel.Mode = .photo, grace: Duration = .zero) -> FoodCaptureModel {
        let model = FoodCaptureModel(mode: mode, meal: .lunch, service: kitchen, products: kitchen, locale: "en", grace: grace)
        model.appeared()
        return model
    }

    private func until(_ condition: () async -> Bool) async {
        for _ in 0..<400 {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    @Test func aGoodPhotoIsEstimatedWithItsNoteAndMeal() async throws {
        let model = make()
        model.hint = "no oil"
        await model.use(Drawn.data(Drawn.sharp))
        guard case .estimate(_, let estimate) = model.stage else { Issue.record("no estimate"); return }
        await until { estimate.phase == .result }
        #expect(estimate.phase == .result && estimate.meal == .lunch)
        #expect(estimate.makeInput().thumbnail != nil)
        let sent = try #require(await kitchen.analyses.first)
        guard case .photo(_, let hint) = sent else { Issue.record("no photo sent"); return }
        #expect(hint == "no oil")
    }

    @Test func aPhotoTakenBackInTimeIsNeverSent() async throws {
        let model = make(grace: .milliseconds(80))
        await model.use(Drawn.data(Drawn.sharp))
        #expect(!model.isLive)
        model.retake()
        #expect(model.isLive)
        try await Task.sleep(for: .milliseconds(200))
        #expect(await kitchen.analyses.isEmpty)
    }

    @Test func aPhotoThatArrivesAfterThePageWasClosedIsNeverSent() async throws {
        let model = make()
        model.leave()
        await model.use(Drawn.data(Drawn.sharp))
        try await Task.sleep(for: .milliseconds(100))
        #expect(await kitchen.analyses.isEmpty)
    }

    @Test func sendingTwiceAsksOnce() async throws {
        let model = make(grace: .milliseconds(50))
        await model.use(Drawn.data(Drawn.dark))
        guard case .doubt(let photo) = model.stage else { Issue.record("not stopped"); return }
        model.send(photo)
        model.send(photo)
        model.appeared()
        try await Task.sleep(for: .milliseconds(300))
        #expect(await kitchen.analyses.count == 1)
    }

    @Test func aMistypedNumberGetsAnAnswer() async {
        let model = make(.barcode)
        model.type("4006381333932")
        #expect(model.product == .mistyped)
        #expect(await kitchen.lookups.isEmpty)
        model.type("4006381333931")
        await until { !model.product.isLooking }
        guard case .found = model.product else { Issue.record("not found"); return }
    }

    /// The camera saw the package on the table while another number was typed.
    @Test func aTypedNumberWinsOverWhatTheCameraSaw() async {
        let model = make(.barcode)
        model.read("4006381333931")
        await until { !model.product.isLooking }
        guard case .found = model.product else { Issue.record("not found"); return }
        model.type("5901234123457")
        await until { model.product == .missing("5901234123457") }
        #expect(model.product == .missing("5901234123457"))
        model.type("5901234123458")
        #expect(model.product == .mistyped)
    }

    /// The unknown package was read by the camera; typing its number looks it up again.
    @Test func anUnknownNumberTypedInIsLookedUpAgain() async {
        let model = make(.barcode)
        model.read("5901234123457")
        await until { model.product == .missing("5901234123457") }
        model.type("5901234123457")
        #expect(model.product == .looking("5901234123457"))
        await until { model.product == .missing("5901234123457") }
        #expect(model.product == .missing("5901234123457"))
    }

    /// A call that ends while the estimate is on screen must not bring the shutter back.
    @Test func aCameraNobodyLooksThroughIsNeverReady() {
        let camera = CameraModel()
        camera.handle(.interrupted(false))
        #expect(camera.state == .starting)
        camera.handle(.code("4006381333931"))
        #expect(camera.code == nil)
    }

    @Test func aDarkPhotoCostsNothingUnlessThePersonWantsIt() async {
        let model = make()
        await model.use(Drawn.data(Drawn.dark))
        guard case .doubt(let photo) = model.stage else { Issue.record("not stopped"); return }
        #expect(photo.problem == .dark)
        #expect(await kitchen.analyses.isEmpty)
        model.send(photo)
        await until { await !kitchen.analyses.isEmpty }
        #expect(await kitchen.analyses.count == 1)
    }

    @Test func aCameraThatGivesNothingSaysSo() async {
        let model = make()
        await model.use(nil)
        #expect(model.photoFailed && model.isLive)
        await model.use(Data([1, 2, 3]))
        #expect(model.photoFailed && model.isLive)
        await model.use(Drawn.data(Drawn.sharp))
        #expect(!model.photoFailed)
    }

    @Test func aProductIsLookedUpOnceAndAddedInItsPortion() async {
        let model = make(.barcode)
        model.read("4006381333931")
        model.read("4006381333931")
        await until { !model.product.isLooking }
        guard case .found(let food) = model.product else { Issue.record("not found"); return }
        #expect(await kitchen.lookups.count == 1)
        let scale = PortionScale(grams: food.defaultGrams)
        #expect(model.entry(for: food, tick: scale.start).calories == 202.5)
        let double = model.entry(for: food, tick: scale.tick(factor: 2))
        #expect(double.calories == 405 && double.source == .barcode && double.meal == .lunch)
    }

    @Test func anUnknownProductIsNotAskedAgainButANetworkErrorIs() async {
        let model = make(.barcode)
        model.read("96385074")
        await until { model.product == .missing("96385074") }
        model.read("96385074")
        #expect(model.product == .missing("96385074"))
        #expect(await kitchen.lookups.count == 1)

        await kitchen.setOffline(true)
        model.read("4006381333931")
        await until { model.product == .failed("4006381333931") }
        await kitchen.setOffline(false)
        model.read("4006381333931")
        await until { !model.product.isLooking }
        #expect(await kitchen.lookups.count == 3)
        guard case .found = model.product else { Issue.record("not found after the retry"); return }
    }

    @Test func codesAreLeftAloneWhileAPhotoIsWanted() async {
        let model = make(.photo)
        model.read("4006381333931")
        #expect(model.product == .none)
    }
}

private extension FoodCaptureModel.Product {
    var isLooking: Bool { if case .looking = self { true } else { false } }
}

struct SpeechDictationTests {
    @Test func onlyARealInputFormatCanBeTapped() {
        #expect(SpeechDictation.isUsable(sampleRate: 44_100, channels: 1))
        // What the input node reports while the microphone is taken (e.g. a phone call).
        #expect(!SpeechDictation.isUsable(sampleRate: 0, channels: 1))
        #expect(!SpeechDictation.isUsable(sampleRate: 48_000, channels: 0))
    }
}
