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
        case failed(String)
    }

    var mode: Mode
    private(set) var stage: Stage = .live
    private(set) var product: Product = .none
    /// "No oil, half a portion": goes along with the photo.
    var hint = ""
    /// The camera or the library gave nothing usable.
    private(set) var photoFailed = false

    let meal: MealType
    @ObservationIgnored private let eatenAt: () -> Date
    @ObservationIgnored private let service: (any FoodAnalyzeService)?
    @ObservationIgnored private let products: any PackagedFoodService
    @ObservationIgnored private let locale: String
    /// Time to see the photo and take it back before it is sent.
    @ObservationIgnored private let grace: Duration
    @ObservationIgnored private var sending: Task<Void, Never>?
    @ObservationIgnored private var lookup: Task<Void, Never>?

    init(
        mode: Mode, meal: MealType, eatenAt: @escaping () -> Date = Date.init, service: (any FoodAnalyzeService)?,
        products: any PackagedFoodService, locale: String, grace: Duration = .milliseconds(900)
    ) {
        self.mode = mode
        self.meal = meal
        self.eatenAt = eatenAt
        self.service = service
        self.products = products
        self.locale = locale
        self.grace = grace
    }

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
        model.meal = meal
        model.eatenAt = eatenAt()
        model.hint = hint
        stage = .estimate(photo, model)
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

    func leave() {
        sending?.cancel()
        lookup?.cancel()
    }

    // MARK: Barcode

    /// Whether a code that comes into view is wanted: not while a product is open or on its way.
    var isLooking: Bool {
        switch product {
        case .none, .missing, .failed: true
        case .looking, .found: false
        }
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
