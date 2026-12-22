// Finds one-frame flashes, short blinks and hard jumps in a simulator recording; see record.sh.
// scan VIDEO [OUTDIR FROM TO]  with OUTDIR also writes the frames between FROM and TO seconds
import AVFoundation
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let asset = AVURLAsset(url: URL(fileURLWithPath: args[1]))
let done = DispatchSemaphore(value: 0)
_ = Task {
    let track = try await asset.loadTracks(withMediaType: .video)[0]
    let reader = try AVAssetReader(asset: asset)
    let out = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
    reader.add(out); reader.startReading()
    let gw = 24, gh = 52
    var grids: [([Float], Double)] = []
    let ctx = CIContext()
    let outDir = args.count > 4 ? args[2] : nil
    let from = args.count > 4 ? Double(args[3])! : 0, to = args.count > 4 ? Double(args[4])! : 0
    while let s = out.copyNextSampleBuffer(), let b = CMSampleBufferGetImageBuffer(s) {
        let t = CMSampleBufferGetPresentationTimeStamp(s).seconds
        CVPixelBufferLockBaseAddress(b, .readOnly)
        let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b), row = CVPixelBufferGetBytesPerRow(b)
        let p = CVPixelBufferGetBaseAddress(b)!.assumingMemoryBound(to: UInt8.self)
        var g = [Float](repeating: 0, count: gw * gh)
        for y in 0..<gh { for x in 0..<gw {
            var sum: Float = 0
            for j in 0..<4 { for i in 0..<4 {
                let px = (x * 4 + i) * w / (gw * 4), py = (y * 4 + j) * h / (gh * 4)
                let o = py * row + px * 4
                sum += Float(p[o]) * 0.11 + Float(p[o + 1]) * 0.59 + Float(p[o + 2]) * 0.3
            } }
            g[y * gw + x] = sum / 16
        } }
        CVPixelBufferUnlockBaseAddress(b, .readOnly)
        grids.append((g, t))
        if let outDir, t >= from, t <= to {
            let img = CIImage(cvPixelBuffer: b).transformed(by: .init(scaleX: 0.3, y: 0.3))
            let url = URL(fileURLWithPath: outDir).appendingPathComponent(String(format: "%08.3f.png", t))
            try? ctx.writePNGRepresentation(of: img, to: url, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
        }
    }
    func diff(_ a: Int, _ b: Int) -> Float { zip(grids[a].0, grids[b].0).reduce(0) { $0 + abs($1.0 - $1.1) } / Float(gw * gh) }
    print("frames \(grids.count) length \(grids.last?.1 ?? 0)")
    for i in 1..<max(grids.count - 1, 1) {
        let a = diff(i - 1, i), b = diff(i, i + 1), c = diff(i - 1, i + 1)
        if a > 3, b > 3, c < min(a, b) * 0.35 { print(String(format: "flash at %.3f  in %.1f out %.1f across %.1f", grids[i].1, a, b, c)) }
    }
    // Jumps: one big step while the picture stands still before and after. Short stays: away and back within 0.2 s.
    let mean = grids.map { $0.0.reduce(0, +) / Float(gw * gh) }
    for i in 2..<max(grids.count - 2, 2) {
        let step = diff(i - 1, i)
        if step > 6, diff(i - 2, i - 1) < 0.6, diff(i, i + 1) < 0.6 { print(String(format: "jump at %.3f step %.1f mean %.0f -> %.0f", grids[i].1, step, mean[i - 1], mean[i])) }
        for k in 2..<8 where i + k < grids.count && grids[i + k].1 - grids[i - 1].1 < 0.25 {
            if diff(i - 1, i) > 4, diff(i - 1, i + k) < 1, diff(i - 1, i + k / 2) > 4 { print(String(format: "blink at %.3f for %d frames", grids[i].1, k)); break }
        }
    }
    done.signal()
}
done.wait()
