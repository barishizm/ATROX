import DesignSystem
import SwiftUI
import UIKit

/// Loads exercise thumbnails: the copy bundled with the app first, otherwise Supabase Storage with an on-disk
/// cache (P027 naming: `<hash>.t.webp`). Memory-cached; decoding happens off the main thread.
actor ThumbnailLoader {
    static let shared = ThumbnailLoader()

    private let memory = NSCache<NSString, UIImage>()
    private var baseURL: URL?
    private let session: URLSession

    init() {
        let cache = URLCache(memoryCapacity: 4 << 20, diskCapacity: 64 << 20, directory: nil)
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = cache
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        session = URLSession(configuration: configuration)
        memory.countLimit = 400
        // Decoded bitmaps, not files, fill memory: cap them by size so a long scroll cannot grow without bound (P098).
        memory.totalCostLimit = 24 << 20
    }

    /// `https://<project>.supabase.co/storage/v1/object/public/exercise-images`
    func configure(storageBaseURL: URL?) { baseURL = storageBaseURL }

    private static func cost(of image: UIImage) -> Int {
        Int(image.size.width * image.scale * image.size.height * image.scale) * 4
    }

    func image(named fileName: String) async -> UIImage? {
        let key = fileName as NSString
        if let cached = memory.object(forKey: key) { return cached }
        let stem = (fileName as NSString).deletingPathExtension
        let image: UIImage?
        if let url = Bundle.main.url(forResource: stem, withExtension: "webp") {
            image = UIImage(contentsOfFile: url.path)
        } else if let baseURL, let (data, response) = try? await session.data(from: baseURL.appendingPathComponent(fileName)),
                  (response as? HTTPURLResponse)?.statusCode == 200 {
            image = UIImage(data: data)
        } else {
            image = nil
        }
        // Decode here, off the main thread, instead of lazily during the first draw.
        guard let image else { return nil }
        let ready = image.preparingForDisplay() ?? image
        memory.setObject(ready, forKey: key, cost: Self.cost(of: ready))
        return ready
    }
}

extension View {
    /// The technique pictures come from a bright red gym. Graded cool and quiet they belong to the app's own photographs, and
    /// blue and apricot stay the only colours that mean something.
    func nightGraded() -> some View {
        saturation(0.3).contrast(1.1).colorMultiply(Color(red: 0.82, green: 0.88, blue: 1))
    }
}

struct ExerciseThumbnail: View {
    let fileName: String?
    var size: CGFloat = 56
    var radius: CGFloat = Radius.sm
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            DSColor.surfaceRaised
            if let image {
                Image(uiImage: image).resizable().scaledToFill().nightGraded()
            } else {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(DSFont.fitted(size * 0.4, weight: .regular))
                    .foregroundStyle(DSColor.textTertiary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
        .task(id: fileName) {
            guard let fileName else { image = nil; return }
            image = await ThumbnailLoader.shared.image(named: fileName)
        }
    }
}
