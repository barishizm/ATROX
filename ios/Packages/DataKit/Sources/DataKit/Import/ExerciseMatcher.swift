import Foundation

/// Finds the catalogue exercise another app's exercise name stands for. Hevy and Strong write "Bench Press (Barbell)":
/// the movement, then the equipment in brackets.
public struct ExerciseMatcher: Sendable {
    public enum Match: Sendable, Equatable {
        /// The same exercise.
        case certain(String)
        /// Every word fits but the pairing was worked out, so it is shown for a look.
        case likely(String)
        /// Nothing fits; the muscle the name points to, if any.
        case none(muscle: String?)

        public var exerciseId: String? {
            switch self {
            case .certain(let id), .likely(let id): id
            case .none: nil
            }
        }
    }

    private let items: [ExerciseListItem]
    private let byName: [String: String]
    /// Former names two exercises share, and the one people do more: certain as this app wrote it ("Barfiks"), a guess
    /// when it was put together from another app's brackets ("Lateral Raise (Cable)").
    private let shared: [String: String]
    private let known: Set<String>

    public init(items: [ExerciseListItem]) {
        self.items = items
        known = Set(items.map(\.id))
        let names = Dictionary(items.flatMap { item in item.foldedNames.map { (Self.key($0), item.id) } }, uniquingKeysWith: { first, _ in first })
        // The names an exercise used to have are among its aliases: a file this app wrote before a rename still fits.
        let aliases = Dictionary(items.flatMap { item in Set(item.foldedAliases.map(Self.key)).map { ($0, [item]) } }, uniquingKeysWith: +)
        byName = names.merging(aliases.compactMapValues { $0.count == 1 ? $0[0].id : nil }) { name, _ in name }
        shared = aliases.compactMapValues { sharing in
            let ranked = sharing.sorted { $0.staple < $1.staple }
            return ranked.count > 1 && ranked[0].staple < ranked[1].staple ? ranked[0].id : nil
        }
    }

    public func match(_ name: String) -> Match {
        let (base, equipment) = Self.split(name)
        let key = Self.key(base)
        // Help is not load: an assisted dip is not a dip with less weight, so it never becomes the plain exercise.
        if equipment == "assisted", Self.table["\(key)|assisted"] == nil { return .none(muscle: Self.muscle(for: key)) }
        if let equipment, let id = Self.table["\(key)|\(equipment)"], known.contains(id) { return .certain(id) }
        if equipment == nil, let id = Self.table[key], known.contains(id) { return .certain(id) }
        let spoken = Self.key([equipment ?? "", base].joined(separator: " "))
        if let id = byName[Self.key(name)] ?? byName[spoken] ?? shared[Self.key(name)] { return .certain(id) }
        if let id = shared[spoken] { return .likely(id) }
        if let id = search(base, equipment: equipment) { return .likely(id) }
        // Known without its equipment ("Shrug (Smith Machine)"): the movement is right, the tool is not.
        if let id = Self.table[key], known.contains(id) { return .likely(id) }
        return .none(muscle: Self.muscle(for: key))
    }

    /// Whether the weight of this exercise is help, not load.
    public static func isAssisted(_ name: String) -> Bool { SearchFolding.fold(name).contains("assisted") }

    // MARK: Search

    private func search(_ base: String, equipment: String?) -> String? {
        let wanted = equipment.flatMap { Self.catalogEquipment[$0] }
        let pool = items.filter { item in
            guard !item.isCustom || equipment == nil else { return false }
            guard let wanted else { return true }
            return wanted.contains(item.equipment ?? "none")
        }
        let words = Self.key(base).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return nil }
        // The exercise with the fewest words that were not asked for.
        return pool.compactMap { item -> (item: ExerciseListItem, extra: Int)? in
            let own = Self.key(item.foldedNames[0]).split(separator: " ").map(String.init)
            guard words.allSatisfy(own.contains) else { return nil }
            let tool = Set((equipment ?? "").split(separator: " ").map(String.init))
            return (item, own.filter { !words.contains($0) && !tool.contains($0) }.count)
        }
        .filter { $0.extra <= 2 }
        .min { ($0.extra, $0.item.staple, $0.item.id) < ($1.extra, $1.item.staple, $1.item.id) }?.item.id
    }

    // MARK: Names

    /// "Bench Press (Barbell)" → ("Bench Press", "barbell"). Brackets that hold something else stay in the name.
    static func split(_ name: String) -> (base: String, equipment: String?) {
        guard name.hasSuffix(")"), let open = name.lastIndex(of: "(") else { return (name, nil) }
        let inside = SearchFolding.fold(String(name[name.index(after: open)...].dropLast())).trimmingCharacters(in: .whitespaces)
        guard let equipment = equipmentNames[inside] else { return (name, nil) }
        return (String(name[..<open]).trimmingCharacters(in: .whitespaces), equipment)
    }

    /// Lower case, no punctuation, singular, one spelling: "Bent-Over Rows" and "bent over row" are the same.
    static func key(_ text: String) -> String {
        ExerciseSearch.words(of: SearchFolding.fold(text)).map { word in
            if let same = spelling[word] { return same }
            return word.count > 3 && word.hasSuffix("s") && !word.hasSuffix("ss") && !word.hasSuffix("ps") ? String(word.dropLast()) : word
        }
        .filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static let spelling = [
        "flyes": "fly", "flye": "fly", "flies": "fly", "flys": "fly", "pulldowns": "pulldown", "pushdowns": "pushdown", "raises": "raise",
        "crunches": "crunch", "presses": "press", "lunges": "lunge", "ups": "up", "pullup": "pull up", "pullups": "pull up", "pushup": "push up",
        "pushups": "push up", "chinup": "chin up", "chinups": "chin up", "situp": "sit up", "situps": "sit up", "dips": "dip", "triceps": "tricep",
        "biceps": "bicep", "skullcrusher": "skull crusher", "stepup": "step up", "deadlifts": "deadlift", "and": "", "the": "",
    ]

    private static let equipmentNames = [
        "barbell": "barbell", "dumbbell": "dumbbell", "dumbbells": "dumbbell", "cable": "cable", "machine": "machine", "smith machine": "smith",
        "bodyweight": "bodyweight", "weighted": "weighted", "assisted": "assisted", "weighted bodyweight": "weighted", "assisted bodyweight": "assisted",
        "kettlebell": "kettlebell", "band": "band", "plate": "plate", "ez bar": "ez", "ez-bar": "ez", "trap bar": "trap", "t bar": "tbar",
        "plate loaded": "machine", "machine - plates": "machine", "halter": "barbell", "makine": "machine", "kablo": "cable", "langhantel": "barbell",
        "kurzhantel": "dumbbell", "maschine": "machine", "kabel": "cable", "barra": "barbell", "mancuerna": "dumbbell", "maquina": "machine",
    ]

    private static let catalogEquipment: [String: Set<String>] = [
        "barbell": ["barbell"], "dumbbell": ["dumbbell"], "cable": ["cable"], "machine": ["machine"], "smith": ["machine"],
        "bodyweight": ["body_only", "none", "other"], "weighted": ["body_only", "none", "other"], "assisted": ["body_only", "none", "other", "bands"],
        "kettlebell": ["kettlebell"], "band": ["bands"], "ez": ["ez_bar"], "plate": ["other", "none"], "trap": ["other"], "tbar": ["barbell", "machine"],
    ]

    /// The muscle a name points to, for an exercise the catalogue does not have.
    static func muscle(for key: String) -> String? {
        let hints: [(String, String)] = [
            ("leg curl", "hamstrings"), ("hamstring", "hamstrings"), ("leg press", "quadriceps"), ("calf", "calves"), ("hip thrust", "glutes"),
            ("glute", "glutes"), ("kickback", "glutes"), ("squat", "quadriceps"), ("lunge", "quadriceps"), ("leg", "quadriceps"), ("deadlift", "lower_back"),
            ("tricep", "triceps"), ("skull", "triceps"), ("pushdown", "triceps"), ("dip", "triceps"), ("swing", "glutes"),
            ("wrist", "forearms"), ("grip", "forearms"), ("curl", "biceps"),
            ("bicep", "biceps"), ("shrug", "traps"), ("lateral raise", "shoulders"), ("shoulder", "shoulders"), ("overhead", "shoulders"),
            ("delt", "shoulders"), ("raise", "shoulders"), ("pulldown", "lats"), ("pull up", "lats"), ("chin up", "lats"), ("lat", "lats"),
            ("row", "middle_back"), ("back", "middle_back"), ("fly", "chest"), ("chest", "chest"), ("bench", "chest"), ("push up", "chest"),
            ("press", "chest"), ("crunch", "abdominals"), ("plank", "abdominals"), ("sit up", "abdominals"), ("ab", "abdominals"), ("core", "abdominals"),
            ("neck", "neck"),
        ]
        let words = " \(key) "
        return hints.first { words.contains(" \($0.0)") }?.1
    }

    // MARK: Known names

    /// Names both apps use, "movement|equipment" → catalogue id. Weighted and plain versions of a bodyweight exercise
    /// are one exercise here; the added weight is on the set.
    private static let table: [String: String] = {
        var table: [String: String] = [:]
        for line in names.split(separator: "\n") {
            let parts = line.split(separator: "=").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 else { continue }
            for name in parts[0].split(separator: ",") {
                let halves = name.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                table[halves.count == 2 ? "\(key(halves[0]))|\(halves[1])" : key(halves[0])] = parts[1]
            }
        }
        return table
    }()

    static var tableIds: Set<String> { Set(table.values) }

    private static let names = """
    bench press|barbell, bench press, flat barbell bench press = barbell-bench-press-medium-grip
    bench press|dumbbell = dumbbell-bench-press
    bench press|smith = smith-machine-bench-press
    bench press|machine, machine bench press = machine-bench-press
    bench press close grip|barbell, close grip bench press|barbell, close grip bench press = close-grip-barbell-bench-press
    bench press wide grip|barbell, wide grip bench press|barbell = wide-grip-barbell-bench-press
    incline bench press|barbell, incline bench press = barbell-incline-bench-press-medium-grip
    incline bench press|dumbbell, incline dumbbell press = incline-dumbbell-press
    incline bench press|smith = smith-machine-incline-bench-press
    decline bench press|barbell, decline bench press = decline-barbell-bench-press
    decline bench press|dumbbell = decline-dumbbell-bench-press
    chest press|machine, seated chest press|machine, iso-lateral chest press|machine, hammer strength chest press = leverage-chest-press
    chest press|cable, standing cable chest press = cable-chest-press
    chest fly|dumbbell, fly|dumbbell, chest fly = dumbbell-flyes
    incline chest fly|dumbbell, incline fly|dumbbell = incline-dumbbell-flyes
    chest fly|machine, pec deck, pec deck|machine, butterfly|machine, butterfly = butterfly
    cable crossover, cable fly crossover, cable fly crossovers, chest fly|cable, seated chest fly|cable = cable-crossover
    low cable fly crossover, low cable fly crossovers = low-cable-crossover
    push up, push up|bodyweight, push up|weighted = pushups
    decline push up, decline push up|bodyweight = push-ups-with-feet-elevated
    chest dip, chest dip|bodyweight, chest dip|weighted, dip|bodyweight, dip|weighted, dip = dips-chest-version
    tricep dip, tricep dip|bodyweight, tricep dip|weighted = dips-triceps-version
    seated dip|machine, seated dip machine, dip|machine = dip-machine
    squat|barbell, squat, back squat|barbell, back squat, high bar squat, low bar squat, full squat, full squat|barbell = barbell-full-squat
    squat|bodyweight, bodyweight squat, air squat = bodyweight-squat
    squat|dumbbell = dumbbell-squat
    squat|smith = smith-machine-squat
    front squat|barbell, front squat = front-barbell-squat
    goblet squat, goblet squat|kettlebell, goblet squat|dumbbell = goblet-squat
    hack squat|machine, hack squat = hack-squat
    bulgarian split squat, bulgarian split squat|dumbbell, split squat|dumbbell = split-squat-with-dumbbells
    leg press|machine, leg press, leg press horizontal|machine, seated leg press|machine = leg-press
    leg extension|machine, leg extension = leg-extensions
    lying leg curl|machine, lying leg curl = lying-leg-curls
    seated leg curl|machine, seated leg curl, leg curl|machine = seated-leg-curl
    standing leg curl, standing leg curl|machine = standing-leg-curl
    lunge|dumbbell, walking lunge|dumbbell, lunge = dumbbell-lunges
    lunge|barbell = barbell-lunge
    walking lunge|barbell = barbell-walking-lunge
    walking lunge, walking lunge|bodyweight = bodyweight-walking-lunge
    reverse lunge|dumbbell, reverse lunge = dumbbell-rear-lunge
    step up|barbell = barbell-step-ups
    hip thrust|barbell, hip thrust = barbell-hip-thrust
    hip abduction|machine, hip abductor|machine, hip abduction = thigh-abductor
    hip adduction|machine, hip adductor|machine, hip adduction = thigh-adductor
    standing calf raise|machine, standing calf raise, calf raise|machine, calf raise = standing-calf-raises
    standing calf raise|barbell = standing-barbell-calf-raise
    seated calf raise|machine, seated calf raise, seated calf raise|plate = seated-calf-raise
    calf press|machine, calf press on leg press, calf extension|machine = calf-press-on-the-leg-press-machine
    deadlift|barbell, deadlift, conventional deadlift = barbell-deadlift
    sumo deadlift|barbell, sumo deadlift = sumo-deadlift
    romanian deadlift|barbell, romanian deadlift, rdl = romanian-deadlift
    straight leg deadlift|barbell, stiff leg deadlift|barbell, straight leg deadlift = stiff-legged-barbell-deadlift
    romanian deadlift|dumbbell, straight leg deadlift|dumbbell, stiff leg deadlift|dumbbell = stiff-legged-dumbbell-deadlift
    trap bar deadlift, deadlift|trap = trap-bar-deadlift
    rack pull|barbell, rack pull = rack-pulls
    good morning|barbell, good morning = good-morning
    back extension, back extension|weighted, hyperextension, back extension|bodyweight = hyperextensions-back-extensions
    bent over row|barbell, barbell row, bent over row, pendlay row|barbell, pendlay row = bent-over-barbell-row
    bent over row|dumbbell = bent-over-two-dumbbell-row
    dumbbell row, row|dumbbell, one arm dumbbell row, single arm dumbbell row, bent over one arm row|dumbbell = one-arm-dumbbell-row
    chest supported row|dumbbell, incline row|dumbbell, chest supported incline row|dumbbell = dumbbell-incline-row
    seated cable row, seated row|cable, seated cable row v grip|cable, seated cable row bar grip, row|cable = seated-cable-rows
    seated row|machine, iso lateral row|machine, row|machine, iso-lateral row|machine = leverage-iso-row
    iso lateral high row|machine, high row|machine = leverage-high-row
    t bar row, t bar row|tbar = t-bar-row-with-handle
    inverted row, inverted row|bodyweight = inverted-row
    lat pulldown|cable, lat pulldown|machine, lat pulldown, wide grip lat pulldown|cable, lat pulldown wide grip|cable = wide-grip-lat-pulldown
    lat pulldown close grip|cable, close grip lat pulldown|cable = close-grip-front-lat-pulldown
    reverse grip lat pulldown|cable, lat pulldown underhand|cable = underhand-cable-pulldowns
    single arm lat pulldown, lat pulldown single arm|cable = one-arm-lat-pulldown
    straight arm lat pulldown|cable, straight arm pulldown, rope straight arm pulldown = straight-arm-pulldown
    pull up, pull up|bodyweight, pull up|weighted, wide pull up = pullups
    chin up, chin up|bodyweight, chin up|weighted = chin-up
    pull up|assisted, pull up|band, chin up|assisted = band-assisted-pull-up
    overhead press|barbell, overhead press, military press|barbell, standing military press|barbell, strict military press|barbell = standing-military-press
    shoulder press|barbell, seated overhead press|barbell, seated shoulder press|barbell = barbell-shoulder-press
    shoulder press|dumbbell, overhead press|dumbbell, seated overhead press|dumbbell, seated shoulder press|dumbbell = dumbbell-shoulder-press
    shoulder press|machine, seated shoulder press|machine, overhead press|machine, shoulder press|machine = machine-shoulder-military-press
    arnold press|dumbbell, arnold press = arnold-dumbbell-press
    push press|barbell, push press = push-press
    lateral raise|dumbbell, lateral raise, side lateral raise = side-lateral-raise
    seated lateral raise|dumbbell = seated-side-lateral-raise
    front raise|dumbbell, front raise = front-two-dumbbell-raise
    rear delt reverse fly|dumbbell, reverse fly|dumbbell, rear delt fly|dumbbell, reverse fly = reverse-flyes
    rear delt reverse fly|machine, reverse fly|machine, rear delt fly|machine, reverse pec deck = reverse-machine-flyes
    rear delt reverse fly|cable, reverse fly|cable, rear delt fly|cable = cable-rear-delt-fly
    face pull, face pull|cable = face-pull
    upright row|barbell, upright row = upright-barbell-row
    shrug|barbell, shrug = barbell-shrug
    shrug|dumbbell = dumbbell-shrug
    bicep curl|barbell, curl|barbell, barbell curl = barbell-curl
    bicep curl|dumbbell, curl|dumbbell, bicep curl = dumbbell-bicep-curl
    bicep curl|cable, curl|cable = standing-biceps-cable-curl
    bicep curl|machine, curl|machine = machine-bicep-curl
    ez bar biceps curl, ez bar curl, curl|ez = ez-bar-curl
    hammer curl|dumbbell, hammer curl = hammer-curls
    cross body hammer curl = cross-body-hammer-curl
    incline curl|dumbbell, seated incline curl|dumbbell = incline-dumbbell-curl
    concentration curl, concentration curl|dumbbell = concentration-curls
    preacher curl|barbell, preacher curl = preacher-curl
    preacher curl|machine = machine-preacher-curls
    preacher curl|dumbbell = one-arm-dumbbell-preacher-curl
    reverse curl|barbell, reverse curl = reverse-barbell-curl
    zottman curl|dumbbell, zottman curl = zottman-curl
    tricep pushdown|cable, tricep pushdown, tricep pushdown straight bar|cable = triceps-pushdown
    tricep rope pushdown, tricep pushdown rope|cable, triceps rope pushdown|cable = triceps-pushdown-rope-attachment
    tricep extension|dumbbell, overhead tricep extension|dumbbell = standing-dumbbell-triceps-extension
    tricep extension|cable, overhead tricep extension|cable = cable-rope-overhead-triceps-extension
    tricep extension|barbell, overhead tricep extension|barbell = standing-overhead-barbell-triceps-extension
    tricep extension|machine = machine-triceps-extension
    skullcrusher|barbell, skull crusher, skullcrusher|ez, lying tricep extension|barbell = ez-bar-skullcrusher
    skullcrusher|dumbbell, lying tricep extension|dumbbell = lying-dumbbell-tricep-extension
    tricep kickback|dumbbell, tricep kickback = tricep-dumbbell-kickback
    wrist curl|barbell, seated palms up wrist curl = palms-up-barbell-wrist-curl-over-a-bench
    crunch, crunch|bodyweight, crunch|weighted = crunches
    crunch|cable, cable crunch = cable-crunch
    crunch|machine = ab-crunch-machine
    hanging leg raise, hanging leg raise|bodyweight = hanging-leg-raise
    lying leg raise = flat-bench-lying-leg-raise
    russian twist, russian twist|weighted, russian twist|bodyweight = russian-twist
    sit up, sit up|bodyweight, sit up|weighted = sit-up
    ab wheel, ab wheel rollout = ab-roller
    clean|barbell, clean = clean
    power clean|barbell, power clean = power-clean
    hang clean|barbell, hang clean = hang-clean
    clean and jerk|barbell, clean and jerk = clean-and-jerk
    snatch|barbell, snatch = snatch
    farmer walk, farmer carry = farmers-walk
    """
}
