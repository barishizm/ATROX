// Plays simulator recordings inside the plates made by preview.py: preview BOARD.json OUT.mp4
// 886 x 1920, 30 frames a second, H.264 High 4.0 and a silent stereo track, as App Store Connect asks of an app preview.
import AVFoundation
import CoreGraphics
import Foundation
import ImageIO

struct Clip: Decodable { let film: String; let from: Double; let to: Double }
struct Scene: Decodable { let plate: String; let clips: [Clip] }
struct Board: Decodable { let x, y, width, height, radius: Double; let scenes: [Scene] }

let board = try JSONDecoder().decode(Board.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
let out = URL(fileURLWithPath: CommandLine.arguments[2])
let width = 886, height = 1_920, rate = 30, fade = 10
let space = CGColorSpace(name: CGColorSpace.sRGB)!

/// The recording's frames in order; it only writes one when something moved, so a frame holds until the next.
final class Film {
    private let reader: AVAssetReader
    private let output: AVAssetReaderTrackOutput
    private var next: (image: CGImage, time: Double)?
    private(set) var current: CGImage?

    init(_ clip: Clip) async throws {
        let asset = AVURLAsset(url: URL(fileURLWithPath: clip.film))
        let track = try await asset.loadTracks(withMediaType: .video)[0]
        reader = try AVAssetReader(asset: asset)
        output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        reader.add(output)
        reader.startReading()
        next = read()
    }

    private func read() -> (CGImage, Double)? {
        guard let sample = output.copyNextSampleBuffer(), let buffer = CMSampleBufferGetImageBuffer(sample) else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer), width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer),
            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: space, bitmapInfo: info)!
        return (context.makeImage()!, CMSampleBufferGetPresentationTimeStamp(sample).seconds)
    }

    func image(at time: Double) -> CGImage? {
        while let frame = next, frame.time <= time { current = frame.image; next = read() }
        return current ?? next?.image
    }
}

func context(_ data: UnsafeMutableRawPointer? = nil, bytesPerRow: Int = 0) -> CGContext {
    let made = CGContext(
        data: data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: bytesPerRow, space: space,
        bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
    made.interpolationQuality = .high
    return made
}

try? FileManager.default.removeItem(at: out)
let writer = try AVAssetWriter(outputURL: out, fileType: .mp4)
let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
    AVVideoColorPropertiesKey: [
        AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
    ],
    AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: 11_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264High40,
        AVVideoExpectedSourceFrameRateKey: rate, AVVideoMaxKeyFrameIntervalKey: rate * 2,
    ],
])
let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
    AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000,
])
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width,
    kCVPixelBufferHeightKey as String: height,
])
writer.add(video); writer.add(audio)
writer.startWriting(); writer.startSession(atSourceTime: .zero)

var layout = AudioStreamBasicDescription(
    mSampleRate: 44_100, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
    mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2, mBitsPerChannel: 16, mReserved: 0)
var format: CMAudioFormatDescription?
CMAudioFormatDescriptionCreate(
    allocator: nil, asbd: &layout, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format)
var written = 0

/// Runs beside the pictures: the writer takes no more of one track until the other has caught up.
func silence(until total: Int) async throws {
    while written < total {
        while !audio.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
        let frames = min(4_410, total - written), bytes = frames * 4
        var block: CMBlockBuffer?, sample: CMSampleBuffer?
        CMBlockBufferCreateWithMemoryBlock(
            allocator: nil, memoryBlock: nil, blockLength: bytes, blockAllocator: nil, customBlockSource: nil, offsetToData: 0,
            dataLength: bytes, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        CMBlockBufferFillDataBytes(with: 0, blockBuffer: block!, offsetIntoDestination: 0, dataLength: bytes)
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: nil, dataBuffer: block!, formatDescription: format!, sampleCount: frames,
            presentationTimeStamp: CMTime(value: CMTimeValue(written), timescale: 44_100), packetDescriptions: nil, sampleBufferOut: &sample)
        audio.append(sample!)
        written += frames
    }
    audio.markAsFinished()
}
let length = board.scenes.flatMap(\.clips).reduce(0) { $0 + Int(($1.to - $1.from) * Double(rate)) }
let sound = Task.detached { try await silence(until: length * 44_100 / rate) }

var count = 0
var last: CGImage?
let screen = CGRect(x: board.x, y: Double(height) - board.y - board.height, width: board.width, height: board.height)
for scene in board.scenes {
    let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: scene.plate) as CFURL, nil)!
    let plate = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    let before = last
    var step = 0
    for clip in scene.clips {
        let film = try await Film(clip)
        for index in 0..<Int((clip.to - clip.from) * Double(rate)) {
            while !video.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
            CVPixelBufferLockBaseAddress(buffer!, [])
            let canvas = context(CVPixelBufferGetBaseAddress(buffer!), bytesPerRow: CVPixelBufferGetBytesPerRow(buffer!))
            canvas.draw(plate, in: CGRect(x: 0, y: 0, width: width, height: height))
            if let image = film.image(at: clip.from + Double(index) / Double(rate)) {
                canvas.saveGState()
                canvas.addPath(CGPath(roundedRect: screen, cornerWidth: board.radius, cornerHeight: board.radius, transform: nil))
                canvas.clip()
                canvas.draw(image, in: screen)
                canvas.restoreGState()
            }
            if let before, step < fade {
                let t = Double(step + 1) / Double(fade + 1)
                canvas.setAlpha(1 - t * t * (3 - 2 * t))
                canvas.draw(before, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            last = canvas.makeImage()
            CVPixelBufferUnlockBaseAddress(buffer!, [])
            adaptor.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(count), timescale: CMTimeScale(rate)))
            count += 1; step += 1
        }
    }
}
video.markAsFinished()
try await sound.value
await writer.finishWriting()
print(writer.status == .completed ? "\(out.path): \(Double(count) / Double(rate)) s" : "failed: \(String(describing: writer.error))")
