// Words that can be read on a picture of the app: words LANG FILE.png …   → name <tab> words <tab> longest text block <tab> text
// The status bar is left out. Vision reads the picture, so it counts what a person sees, not what VoiceOver says.
import AppKit
import Foundation
import Vision

let args = CommandLine.arguments
let language = args[1] == "tr" ? "tr-TR" : "en-US"
for path in args.dropFirst(2) {
    guard let image = NSImage(contentsOfFile: path)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = [language, "en-US"]
    request.usesLanguageCorrection = false
    request.minimumTextHeight = 0.006
    try? VNImageRequestHandler(cgImage: image).perform([request])
    let lines = (request.results ?? []).filter { $0.boundingBox.midY < 0.93 && $0.confidence >= 0.3 }.compactMap { $0.topCandidates(1).first?.string }
    // A word has a letter in it or is a number; "·", "—" and icons read as single signs are not words.
    let words = lines.joined(separator: " ").split(whereSeparator: \.isWhitespace).filter { word in
        word.contains(where: \.isNumber) || word.filter(\.isLetter).count > 1
    }
    let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
    print("\(name)\t\(words.count)\t\(lines.map(\.count).max() ?? 0)\t\(lines.joined(separator: " / "))")
}
