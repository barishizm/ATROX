import CoachKit
import DataKit
import Foundation
import Observation
import UIKit

/// The food camera: a photo that becomes an estimate, or a barcode that becomes a product.
@MainActor
@Observable
final class FoodCaptureModel {
    enum Mode: CaseIterable { case photo, barcode }

    /// A photo on its way: the upload, the picture on screen and what is wrong with it.
    struct Photo {
        let image: UIImage
        let prepared: FoodImage.Prepared
        let problem: PhotoCheck.Problem?
    }

    enum Stage {
        case live
        /// Something is plainly wrong with the photo; nothing was sent.
        case doubt(Photo)
        case estimate(Photo, FoodAnalyzeModel)
    }

    enum Product: Equatable {
        case none
        case looking(String)
        case found(PackagedFood)
        case missing(String)
        /// Typed in, and the check digit does not fit.
        case mistyped
        case failed(String)
    }

    var mode: Mode
    private(set) var stage: Stage = .live
    private(set) var product: Product = .none
    /// "No oil, half a portion": goes along with the photo.
    var hint = ""
    /// The camera or the library gave nothing usable.
    private(set) var photoFailed = false

    /// Nil until somebody says so: then it is guessed.
    private var chosenMeal: MealType?
    @ObservationIgnored private let guesser: MealGuesser?
    /// False when `eatenAt` only says the day.
    @ObservationIgnored private let knowsTime: Bool
    /// The moment food is written down for: the day on screen, not always today.
    @ObservationIgnored let eatenAt: () -> Date
    @ObservationIgnored private let service: (any FoodAnalyzeService)?
    @ObservationIgnored private let products: any PackagedFoodService
    @ObservationIgnored private let locale: String
    /// Time to see the photo and take it back before it is sent.
    @ObservationIgnored private let grace: Duration
    @ObservationIgnored private var sending: Task<Void, Never>?
    /// Only a page somebody looks at sends anything: a photo that finishes loading after it was closed stays here.
    @ObservationIgnored private var isShown = false
    @ObservationIgnored private var lookup: Task<Void, Never>?

    init(
        mode: Mode, meal: MealType?, guesser: MealGuesser? = nil, knowsTime: Bool = true, eatenAt: @escaping () -> Date = Date.init,
        service: (any FoodAnalyzeService)?,
        products: any PackagedFoodService, locale: String, grace: Duration = .milliseconds(900)
    ) {
        self.mode = mode
        chosenMeal = meal
        self.guesser = guesser
        self.knowsTime = knowsTime
        self.eatenAt = eatenAt
        self.service = service
        self.products = products
        self.locale = locale
        self.grace = grace
    }

    /// Nobody opened this for a meal, so the page lets the guess be corrected.
    var guessesMeal: Bool { guesser != nil }

    var meal: MealType {
        if let chosenMeal { return chosenMeal }
        guard let guesser else { return MealType.suggested(for: eatenAt()) }
        var calories: Double?
        if case .found(let food) = product { calories = food.caloriesPer100g * food.defaultGrams / 100 }
        return guesser.meal(at: eatenAt(), calories: calories, knowsTime: knowsTime)
    }

    func choose(_ meal: MealType) { chosenMeal = meal }

    var isLive: Bool { if case .live = stage { true } else { false } }

    // MARK: Photo

    /// Nil: the camera or the library had no picture to give.
    func use(_ data: Data?) async {
        photoFailed = false
        guard let data, let photo = await Self.read(data) else {
            photoFailed = true
            return
        }
        if photo.problem == nil { send(photo) } else { stage = .doubt(photo) }
    }

    @concurrent private static func read(_ data: Data) async -> Photo? {
        guard let image = FoodImage.decode(data, maxDimension: 1024), let prepared = FoodImage.prepare(image) else { return nil }
        return Photo(image: image, prepared: prepared, problem: image.cgImage.flatMap(PhotoCheck.problem))
    }

    func send(_ photo: Photo) {
        let model = FoodAnalyzeModel(
            source: .photo(jpeg: photo.prepared.jpeg, thumbnail: photo.prepared.thumbnail), service: service, locale: locale
        )
        model.eatenAt = eatenAt()
        model.hint = hint
        if let guesser, chosenMeal == nil { model.guess(with: guesser, knowsTime: knowsTime) } else { model.choose(meal) }
        stage = .estimate(photo, model)
        sending?.cancel()
        sending = nil
        startSending()
    }

    private func startSending() {
        guard isShown, sending == nil, case .estimate(_, let model) = stage, model.phase == .analyzing else { return }
        sending = Task { [grace] in
            try? await Task.sleep(for: grace)
            guard !Task.isCancelled else { return }
            await model.analyze()
        }
    }

    /// Back to the live picture. Inside the grace time nothing has left the phone.
    func retake() {
        sending?.cancel()
        sending = nil
        photoFailed = false
        stage = .live
    }

    /// The time to take a photo back starts when it can be seen.
    func appeared() {
        isShown = true
        startSending()
    }

    func leave() {
        isShown = false
        sending?.cancel()
        sending = nil
        lookup?.cancel()
    }

    // MARK: Barcode

    /// Whether a code that comes into view is wanted: not while a product is open or on its way.
    var isLooking: Bool {
        switch product {
        case .none, .missing, .mistyped, .failed: true
        case .looking, .found: false
        }
    }

    /// A number typed in by hand gets an answer even when it cannot be right, and wins over what the camera saw meanwhile.
    func type(_ text: String) {
        // Also an unknown number asked for again: it is looked up again, and the page shows that it is.
        forgetProduct()
        if ProductCode.normalized(text) == nil { product = .mistyped } else { read(text) }
    }

    func read(_ code: String) {
        guard mode == .barcode, isLooking, let code = ProductCode.normalized(code) else { return }
        // The unknown package is still in front of the camera; asking again would get the same answer.
        if product == .missing(code) { return }
        product = .looking(code)
        lookup = Task {
            do {
                let food = try await products.product(barcode: code)
                guard !Task.isCancelled else { return }
                product = food.map(Product.found) ?? .missing(code)
            } catch {
                if !Task.isCancelled { product = .failed(code) }
            }
        }
    }

    func forgetProduct() {
        lookup?.cancel()
        product = .none
    }

    func entry(for food: PackagedFood, tick: Int) -> FoodEntryInput {
        food.entryInput(meal: meal, eatenAt: eatenAt(), source: .barcode).scaled(by: PortionScale(grams: food.defaultGrams).factor(tick))
    }
}

extension PackagedFood {
    /// One serving. Picked from the search it was chosen by the user, not scanned.
    func entryInput(meal: MealType, eatenAt: Date, source: FoodSource) -> FoodEntryInput {
        FoodEntryInput(eatenAt: eatenAt, meal: meal, name: displayName, source: source, items: [item(grams: defaultGrams)])
    }
}
