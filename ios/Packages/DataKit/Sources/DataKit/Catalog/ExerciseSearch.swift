import Foundation

/// Value-type projection of `Exercise` for the library list: cheap to copy, `Sendable`, and carries everything the
/// search/filter code needs pre-folded so every keystroke only does string comparisons (P030).
public struct ExerciseListItem: Sendable, Identifiable, Hashable {
    public let id: String
    public let nameEn: String
    public let nameTr: String
    public let primaryMuscles: [String]
    public let secondaryMuscles: [String]
    /// nil in the catalog means "no equipment" (bodyweight); filters see it as `ExerciseFilter.noEquipmentToken`.
    public let equipment: String?
    public let isScorable: Bool
    /// Held for a time instead of repeated (plank).
    public let isTimed: Bool
    public let thumbnailName: String?
    /// A user-created exercise (its `id` is the UUID string).
    public let isCustom: Bool
    /// What its weight stands for: "per_side" on plate-loaded machines, "per_hand" with dumbbells …; nil when unknown.
    public let loadConvention: String?
    /// Folded names + aliases of both languages.
    let searchText: String
    let foldedNames: [String]
    let foldedAliases: [String]
    let words: [String]
    /// Words of each folded name, split once instead of on every keystroke.
    let nameWords: [[String]]
    /// The names written as one word, singular: "pull up", "Pull-Up" and "Pullups" are the same exercise to a person.
    let joinedNames: [String]
    /// Folded names of the main muscle, for queries such as "omuz".
    let muscleWords: [String]
    /// Position among the exercises people do most; lower comes first in search results.
    let staple: Int

    public init(
        id: String, nameEn: String, nameTr: String, aliases: [String] = [],
        primaryMuscles: [String] = [], secondaryMuscles: [String] = [], equipment: String? = nil,
        isScorable: Bool = false, thumbnailName: String? = nil, isCustom: Bool = false, isCore: Bool = false,
        loadConvention: String? = nil, isTimed: Bool = false
    ) {
        self.id = id
        self.nameEn = nameEn
        self.nameTr = nameTr
        self.primaryMuscles = primaryMuscles
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
        self.isScorable = isScorable
        self.isTimed = isTimed
        self.thumbnailName = thumbnailName
        self.isCustom = isCustom
        self.loadConvention = loadConvention
        let names = [SearchFolding.fold(nameEn), SearchFolding.fold(nameTr)]
        foldedNames = names
        foldedAliases = aliases.map(SearchFolding.fold)
        nameWords = names.map(ExerciseSearch.words(of:))
        joinedNames = nameWords.map(ExerciseSearch.joined)
        searchText = ([nameEn, nameTr] + aliases).map(SearchFolding.fold).joined(separator: " ")
        words = ExerciseSearch.words(of: searchText)
        muscleWords = primaryMuscles.first.map { MuscleTerms.terms(for: $0).map(SearchFolding.fold) } ?? []
        // The user's own exercises were made to be used.
        staple = isCustom ? 0 : ExerciseStaples.rank(of: id, isCore: isCore)
    }

    public init(_ exercise: Exercise) {
        self.init(
            id: exercise.id, nameEn: exercise.nameEn, nameTr: exercise.nameTr,
            aliases: exercise.aliasesEn + exercise.aliasesTr,
            primaryMuscles: exercise.primaryMuscles, secondaryMuscles: exercise.secondaryMuscles,
            equipment: exercise.equipment,
            isScorable: exercise.scoringTypeRaw != "none",
            thumbnailName: exercise.imagePaths.first.map(ImageNaming.thumb(forFull:)), isCore: exercise.isCore,
            loadConvention: exercise.loadConvention, isTimed: exercise.scoringTypeRaw == "time"
        )
    }

    public init(_ custom: CustomExercise) {
        self.init(
            id: custom.id.uuidString, nameEn: custom.name, nameTr: custom.name, aliases: custom.aliases,
            primaryMuscles: custom.primaryMuscles, secondaryMuscles: custom.secondaryMuscles,
            equipment: custom.equipment, isScorable: custom.scoringTypeRaw != "none", isCustom: true, loadConvention: custom.loadConvention
        )
    }

    public func name(languageCode: String) -> String { languageCode == "tr" ? nameTr : nameEn }
    public var primaryMuscle: String? { primaryMuscles.first }
}

/// Muscle / equipment / scorable filters; the three combine with AND, values inside one group with OR.
public struct ExerciseFilter: Sendable, Equatable {
    public static let noEquipmentToken = "none"

    public var muscles: Set<String>
    public var equipment: Set<String>
    public var scorableOnly: Bool

    public init(muscles: Set<String> = [], equipment: Set<String> = [], scorableOnly: Bool = false) {
        self.muscles = muscles
        self.equipment = equipment
        self.scorableOnly = scorableOnly
    }

    public var isActive: Bool { !muscles.isEmpty || !equipment.isEmpty || scorableOnly }
    public var activeCount: Int { (muscles.isEmpty ? 0 : 1) + (equipment.isEmpty ? 0 : 1) + (scorableOnly ? 1 : 0) }

    public func matches(_ item: ExerciseListItem) -> Bool {
        if scorableOnly, !item.isScorable { return false }
        if !muscles.isEmpty, muscles.isDisjoint(with: item.primaryMuscles) { return false }
        if !equipment.isEmpty, !equipment.contains(item.equipment ?? Self.noEquipmentToken) { return false }
        return true
    }

    /// Equipment the user can realistically use, derived from onboarding's "equipment access" answer.
    /// nil = no restriction (full gym).
    public static func suggestedEquipment(for access: EquipmentAccess) -> Set<String>? {
        let none = noEquipmentToken
        switch access {
        case .fullGym: return nil
        case .homeBarbell: return ["barbell", "ez_bar", "dumbbell", "body_only", "bands", "kettlebell", "foam_roll", none]
        case .homeDumbbell: return ["dumbbell", "kettlebell", "body_only", "bands", "foam_roll", none]
        case .bodyweightOnly: return ["body_only", "bands", "foam_roll", none]
        }
    }

    /// A default filter for the user's equipment access (empty for a full gym).
    public static func suggested(for access: EquipmentAccess) -> ExerciseFilter {
        ExerciseFilter(equipment: suggestedEquipment(for: access) ?? [])
    }
}

public enum ExerciseSearch {
    private struct Scored {
        let item: ExerciseListItem
        let tier: Tier
        let used: Bool
        let length: Int
    }

    /// Lower is better: the whole name, name prefix, name word-start, the main muscle typed out ("omuz"), name contains, alias/any
    /// word-start, alias/any contains, start of the main muscle's name, typo-tolerant (one edit per token).
    enum Tier: Int {
        case exactName, namePrefix, nameWord, muscleName, nameContains, aliasWord, aliasContains, muscle, typo

        /// Within a group the exercises people do come first, whatever part of the name matched: a word at the start of
        /// "Bench Jump" says no more about what was meant than the same word inside "Barbell Bench Press".
        var group: Int {
            switch self {
            case .exactName: 0
            case .namePrefix, .nameWord, .muscleName: 1
            case .nameContains: 2
            case .aliasWord, .aliasContains: 3
            case .muscle: 4
            case .typo: 5
            }
        }
    }

    /// Items matching `query` best first; an empty query returns `items` unchanged. Accent, case and Turkish
    /// dotted/dotless i are ignored, so "sinav" finds "Şınav".
    /// - Parameter used: exercises the user has trained; they lead the results of their group.
    public static func rank(query: String, in items: [ExerciseListItem], used: Set<String> = []) -> [ExerciseListItem] {
        let folded = SearchFolding.fold(query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !folded.isEmpty else { return items }
        let tokens = words(of: folded)
        let whole = joined(tokens)
        let typed = tokens.map { Array($0.utf8) }
        var scored: [Scored] = []
        for item in items {
            guard let tier = tier(of: item, query: folded, tokens: tokens, whole: whole, typed: typed) else { continue }
            scored.append(Scored(
                item: item, tier: tier, used: used.contains(item.id), length: item.foldedNames.map(\.count).min() ?? 0
            ))
        }
        scored.sort {
            if $0.tier.group != $1.tier.group { return $0.tier.group < $1.tier.group }
            if $0.used != $1.used { return $0.used }
            if $0.item.staple != $1.item.staple { return $0.item.staple < $1.item.staple }
            if $0.tier != $1.tier { return $0.tier.rawValue < $1.tier.rawValue }
            if $0.length != $1.length { return $0.length < $1.length }
            return $0.item.id < $1.item.id
        }
        return scored.map(\.item)
    }

    static func tier(of item: ExerciseListItem, query: String, tokens: [String], whole: String, typed: [[UInt8]]) -> Tier? {
        if item.foldedNames.contains(query) || item.joinedNames.contains(whole) { return .exactName }
        if item.foldedNames.contains(where: { $0.hasPrefix(query) }) { return .namePrefix }
        if item.nameWords.contains(where: { $0.contains { $0.hasPrefix(query) } }) { return .nameWord }
        if tokens.count > 1, item.nameWords.contains(where: { allTokensPrefix(tokens, in: $0) }) { return .nameWord }
        if item.muscleWords.contains(query) { return .muscleName }
        if item.foldedNames.contains(where: { $0.contains(query) }) { return .nameContains }
        if whole.count >= 5, item.joinedNames.contains(where: { $0.contains(whole) }) { return .nameContains }
        if item.words.contains(where: { $0.hasPrefix(query) }) || allTokensPrefix(tokens, in: item.words) { return .aliasWord }
        if item.searchText.contains(query) { return .aliasContains }
        if query.count >= 3, item.muscleWords.contains(where: { $0.hasPrefix(query) }) { return .muscle }
        if typed.allSatisfy({ token in item.words.contains { fuzzyPrefix(token, of: $0) } }) { return .typo }
        return nil
    }

    private static func allTokensPrefix(_ tokens: [String], in words: [String]) -> Bool {
        tokens.allSatisfy { token in words.contains { $0.hasPrefix(token) } }
    }

    /// "pull", "ups" → "pullup"
    static func joined(_ words: [String]) -> String {
        let text = words.joined()
        return text.count > 4 && text.hasSuffix("s") && !text.hasSuffix("ss") ? String(text.dropLast()) : text
    }

    static func words(of text: String) -> [String] {
        text.split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// True when `token` is within one edit (insert/delete/substitute/transposition) of the start of `word`.
    /// Only for tokens of 4+ characters, otherwise short queries would match everything.
    static func fuzzyPrefix(_ token: String, of word: String) -> Bool { fuzzyPrefix(Array(token.utf8), of: word) }

    /// Runs over every word of the catalog on each keystroke, so it walks the bytes in place instead of copying words.
    /// Folded text is plain ASCII, where a byte is a character.
    private static func fuzzyPrefix(_ token: [UInt8], of word: String) -> Bool {
        guard token.count >= 4, word.utf8.count >= token.count - 1 else { return false }
        return word.utf8.withContiguousStorageIfAvailable { withinOneEdit(token, ofPrefix: $0) }
            ?? Array(word.utf8).withUnsafeBufferPointer { withinOneEdit(token, ofPrefix: $0) }
    }

    /// At the first difference the one allowed edit has to be spent; the rest must match as it stands.
    private static func withinOneEdit(_ token: [UInt8], ofPrefix word: UnsafeBufferPointer<UInt8>) -> Bool {
        var index = 0
        while index < token.count, index < word.count, token[index] == word[index] { index += 1 }
        guard index < token.count else { return true }
        func rest(from start: Int, at offset: Int) -> Bool {
            let length = max(0, token.count - start)
            guard length > 0 else { return true }
            guard offset + length <= word.count else { return false }
            for step in 0..<length where token[start + step] != word[offset + step] { return false }
            return true
        }
        if rest(from: index + 1, at: index + 1) || rest(from: index + 1, at: index) || rest(from: index, at: index + 1) { return true }
        let isSwapped = index + 1 < token.count && index + 1 < word.count
            && token[index] == word[index + 1] && token[index + 1] == word[index]
        return isSwapped && rest(from: index + 2, at: index + 2)
    }
}
