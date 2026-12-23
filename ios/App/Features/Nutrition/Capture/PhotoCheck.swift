import CoreGraphics
import Foundation

/// Looks at a photo before it costs one of the day's analyses. It only stops what is plainly useless: too dark to see
/// anything, or blurred as a whole. The person can send it all the same.
enum PhotoCheck {
    enum Problem: Equatable { case dark, blurred }

    private static let side = 256
    /// Mean brightness (0…255) of a photo with the lens covered or the light off.
    static let darkest = 22.0
    /// Strongest edges (99th percentile of the Laplacian) of a photo in which nothing at all is sharp.
    static let softest = 14.0

    static func problem(in image: CGImage) -> Problem? {
        guard let pixels = grey(image) else { return nil }
        if brightness(pixels) < darkest { return .dark }
        return sharpness(pixels) < softest ? .blurred : nil
    }

    static func grey(_ image: CGImage) -> [UInt8]? {
        var pixels = [UInt8](repeating: 0, count: side * side)
        let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(
                data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn ? pixels : nil
    }

    static func brightness(_ pixels: [UInt8]) -> Double { pixels.reduce(0) { $0 + Double($1) } / Double(pixels.count) }

    /// The sharpest hundredth decides: a sharp plate in front of a soft background is a good photo.
    static func sharpness(_ pixels: [UInt8]) -> Double {
        var edges: [Int] = []
        edges.reserveCapacity(side * side)
        for y in 1..<(side - 1) {
            for x in 1..<(side - 1) {
                let at = y * side + x
                let around = Int(pixels[at - 1]) + Int(pixels[at + 1]) + Int(pixels[at - side]) + Int(pixels[at + side])
                edges.append(abs(4 * Int(pixels[at]) - around))
            }
        }
        edges.sort()
        return Double(edges[edges.count * 99 / 100])
    }
}
