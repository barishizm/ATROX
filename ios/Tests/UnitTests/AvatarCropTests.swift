import DataKit
import Foundation
import Testing
import UIKit

@testable import ATROX

@MainActor
@Suite struct AvatarCropTests {
    @Test func theShortSideFillsTheSquareAndNoEdgeEverShowsEmpty() {
        var state = AvatarCropState(imageSize: CGSize(width: 4000, height: 2000), side: 320)
        #expect(state.displaySize == CGSize(width: 640, height: 320))
        state.setOffset(CGSize(width: 1000, height: 1000))
        #expect(state.offset == CGSize(width: 160, height: 0))
        state.setZoom(2)
        #expect(state.displaySize == CGSize(width: 1280, height: 640))
        state.setOffset(CGSize(width: -9999, height: 9999))
        #expect(state.offset == CGSize(width: -480, height: 160))
    }

    @Test func zoomIsBoundedAndPullsTheOffsetBackInside() {
        var state = AvatarCropState(imageSize: CGSize(width: 1000, height: 1000), side: 320)
        state.setZoom(0.2)
        #expect(state.zoom == 1)
        state.setZoom(50)
        #expect(state.zoom == AvatarCropState.maxZoom)
        state.setOffset(CGSize(width: 640, height: 0))
        state.setZoom(1)
        #expect(state.offset == .zero)
    }

    @Test func rendersA512JPEGOfTheVisibleSquare() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 400), format: format).image { context in
            UIColor.red.setFill(); context.fill(CGRect(x: 0, y: 0, width: 400, height: 400))
            UIColor.blue.setFill(); context.fill(CGRect(x: 400, y: 0, width: 400, height: 400))
        }
        var state = AvatarCropState(imageSize: photo.size, side: 320)
        state.setOffset(CGSize(width: -160, height: 0))   // slide the photo left: the right (blue) half is what shows
        let data = try #require(state.jpeg(from: photo))
        let result = try #require(UIImage(data: data)?.cgImage)
        #expect(result.width == 512 && result.height == 512)
        // Sample the centre pixel by drawing it into a 1x1 RGBA context.
        var rgba = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(
            data: &rgba, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(result, in: CGRect(x: -256, y: -256, width: 512, height: 512))
        #expect(rgba[2] > 150 && rgba[0] < 100)   // blue dominates: the right half of the photo is what shows
    }

    @Test func decodingScalesAHugePhotoDown() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let big = UIGraphicsImageRenderer(size: CGSize(width: 3000, height: 1500), format: format).jpegData(withCompressionQuality: 0.5) { context in
            UIColor.green.setFill(); context.fill(CGRect(x: 0, y: 0, width: 3000, height: 1500))
        }
        let image = try #require(AvatarCropState.decode(big, maxPixel: 1000))
        #expect(max(image.size.width, image.size.height) <= 1000)
    }
}
