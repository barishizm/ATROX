import CoreGraphics

/// How far down each day photograph its subject sits, by `TrainingArt` name, so a crop wider than the picture shows that
/// part of it. Shared: the widgets show the same photographs.
enum PhotoFocus {
    static func of(_ art: String) -> CGFloat {
        switch art {
        case "shoulders": 0.25
        case "pull", "full", "shoulders2", "arms2": 0.3
        case "push", "push2", "legs", "pull2", "clap": 0.36
        case "deadlift": 0.5
        default: 0.42
        }
    }
}
