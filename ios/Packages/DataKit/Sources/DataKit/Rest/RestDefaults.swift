import Foundation

/// Default rest after a set when the program does not say: longer for compound lifts, shorter for isolation.
public enum RestDefaults {
    public static let compoundSeconds = 120
    public static let isolationSeconds = 75
    public static let fallbackSeconds = 90

    /// The routine row's own rest wins, then what the user picked for the exercise; else by the catalog `mechanic`
    /// ("compound" / "isolation"); else 90 s.
    /// `base` is the rest after a heavy compound set, a setting; lighter work rests in proportion, on the quarter minute.
    public static func seconds(program: Int?, chosen: Int? = nil, mechanic: String?, base: Int = compoundSeconds) -> Int {
        if let program, program > 0 { return program }
        if let chosen, chosen > 0 { return chosen }
        switch mechanic?.lowercased() {
        case "compound": return base
        case "isolation": return scaled(isolationSeconds, base: base)
        default: return scaled(fallbackSeconds, base: base)
        }
    }

    private static func scaled(_ seconds: Int, base: Int) -> Int {
        guard base != compoundSeconds else { return seconds }
        return max(Int((Double(seconds * base) / Double(compoundSeconds) / 15).rounded()) * 15, 30)
    }
}
