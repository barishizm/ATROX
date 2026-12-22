import Foundation

/// The lifts most people mean when they type one word, most common first. Search puts them ahead of the catalog's many
/// variations ("bench" is the bench press, not the bench jump) and the library offers the first of them as "Popular".
public enum ExerciseStaples {
    public static let ids: [String] = [
        "barbell-bench-press-medium-grip", "barbell-full-squat", "barbell-deadlift", "barbell-shoulder-press",
        "bent-over-barbell-row", "pullups", "wide-grip-lat-pulldown", "dumbbell-bench-press", "romanian-deadlift", "leg-press",
        "barbell-incline-bench-press-medium-grip", "dumbbell-shoulder-press", "seated-cable-rows", "side-lateral-raise",
        "barbell-curl", "triceps-pushdown", "leg-extensions", "lying-leg-curls", "barbell-hip-thrust", "incline-dumbbell-press",
        "one-arm-dumbbell-row", "dumbbell-bicep-curl", "hammer-curls", "standing-calf-raises", "pushups", "dips-chest-version",
        "standing-military-press", "chin-up", "seated-leg-curl", "face-pull", "dumbbell-flyes", "cable-crossover",
        "front-barbell-squat", "goblet-squat", "dumbbell-lunges", "ez-bar-curl", "dips-triceps-version", "butterfly",
        "hack-squat", "sumo-deadlift", "close-grip-barbell-bench-press", "triceps-pushdown-rope-attachment",
        "machine-shoulder-military-press", "plank", "crunches", "cable-crunch", "hanging-leg-raise",
    ]

    static let order: [String: Int] = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, $0) })

    /// Lower comes first: the staples in order, then the catalog's core exercises, then everything else.
    static func rank(of id: String, isCore: Bool) -> Int { order[id] ?? (isCore ? ids.count : ids.count + 1) }
}

/// What people call the muscles, in both languages, so "omuz" or "chest" finds exercises that train them.
enum MuscleTerms {
    static func terms(for muscle: String) -> [String] { table[muscle] ?? [] }

    private static let table: [String: [String]] = [
        "abdominals": ["abs", "abdominals", "core", "karın"], "abductors": ["abductors", "hip", "kalça"],
        "adductors": ["adductors", "inner thigh", "iç bacak"], "biceps": ["biceps", "arms", "biseps", "pazı", "kol"],
        "calves": ["calves", "calf", "baldır", "kalf"], "chest": ["chest", "pecs", "göğüs"],
        "forearms": ["forearms", "ön kol"], "glutes": ["glutes", "kalça"], "hamstrings": ["hamstrings", "legs", "arka bacak"],
        "lats": ["lats", "back", "kanat", "sırt"], "lower_back": ["lower back", "bel"],
        "middle_back": ["middle back", "back", "sırt"], "neck": ["neck", "boyun"],
        "quadriceps": ["quads", "quadriceps", "legs", "ön bacak"], "shoulders": ["shoulders", "delts", "omuz"],
        "traps": ["traps", "trapez"], "triceps": ["triceps", "arms", "triseps", "arka kol"],
    ]
}
