import SwiftUI

/// The outline of everything that is pressed: a rectangle with soft corners. The corner follows the height, up to
/// `Radius.button`, so a 54 pt action and a 28 pt chip look like the same shape at two sizes.
public struct DSButtonShape: InsettableShape {
    /// Corner radius as a share of the height; 0.5 would be a capsule.
    static let cornerRatio: CGFloat = 0.25
    private var inset: CGFloat = 0

    public init() {}

    public func path(in rect: CGRect) -> Path {
        let corner = min(rect.height * Self.cornerRatio, Radius.button)
        return Path(roundedRect: rect.insetBy(dx: inset, dy: inset), cornerRadius: max(corner - inset, 0), style: .continuous)
    }

    public func inset(by amount: CGFloat) -> DSButtonShape {
        var shape = self
        shape.inset += amount
        return shape
    }
}

extension ButtonBorderShape {
    /// The same corners for system-drawn `bordered` and `borderedProminent` buttons, which take a fixed radius.
    public static var dsButton: ButtonBorderShape { .roundedRectangle(radius: Radius.sm) }
}
