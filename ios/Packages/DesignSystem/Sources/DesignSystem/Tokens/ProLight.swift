import SwiftUI

/// The lamps behind the figure on the page of ATROX Pro: the hues of the score levels at full strength, from blue to gold. The
/// colour of that page is in its light alone; the body, the icons and the button are black and white.
public enum ProLight {
    static let hues = [RGB(hex: 0x1FA2FF), RGB(hex: 0x7D5CFF), RGB(hex: 0xFF3E8F), RGB(hex: 0xFF6A2B), RGB(hex: 0xFFC22E)]
    /// There and back again, so the end of a turn meets its beginning.
    static let turn = hues + hues.dropFirst().dropLast().reversed()

    /// The light after a share of a turn; whole numbers are the same place.
    public static func color(at share: Double) -> Color {
        let rgb = rgb(at: share)
        return Color(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b)
    }

    static func rgb(at share: Double) -> RGB {
        let place = (share - share.rounded(.down)) * Double(turn.count)
        let index = min(Int(place), turn.count - 1)
        return turn[(index + 1) % turn.count].blended(over: turn[index], alpha: place - Double(index))
    }
}
