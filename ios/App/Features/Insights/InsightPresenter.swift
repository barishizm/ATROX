import DataKit
import DesignSystem
import Foundation

/// An insight with its localized text, ready for a card.
struct InsightItem: Identifiable, Equatable {
    let insight: Insight
    let title: String
    /// The finding in words, its numbers included, and what to do about it.
    let body: String
    /// Only what to do about it: all a card says beside the picture of the numbers.
    let advice: String?
    let actionTitle: String
    let icon: String
    /// Ready-made message for the coach ("Ask the coach").
    let coachPrompt: String
    var subject: InsightSubject
    var picture: InsightPicture?

    var id: UUID { insight.id }
}

/// Looks a String Catalog key up for an explicit locale (the in-app language override does not change the process
/// language) and fills in its arguments.
enum LocalizedText {
    static func string(_ key: String, locale: Locale, _ args: CVarArg...) -> String {
        string(key, locale: locale, arguments: args)
    }

    static func string(_ key: String, locale: Locale, arguments args: [CVarArg]) -> String {
        let format = bundle(for: locale).localizedString(forKey: key, value: key, table: nil)
        return args.isEmpty ? format : String(format: format, locale: locale, arguments: args)
    }

    /// The same for a key written with its arguments in it (`"plates.bar \(name)"`), plural forms included.
    static func text(_ value: String.LocalizationValue, locale: Locale) -> String {
        String(localized: LocalizedStringResource(value, locale: locale))
    }

    static func bundle(for locale: Locale) -> Bundle {
        guard let code = locale.language.languageCode?.identifier, let path = Bundle.main.path(forResource: code, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return .main }
        return bundle
    }
}

/// Turns the text-free `Insight` into localized, non-judging, single-action copy (P069).
enum InsightPresenter {
    /// What a card says: the finding, its numbers, and what to do about it.
    struct Copy {
        let title: String
        var fact: String?
        var advice: String?
    }

    static func item(for insight: Insight, names: [String: String], locale: Locale, evidence: InsightEvidence = InsightEvidence()) -> InsightItem {
        let copy = copy(for: insight, names: names, locale: locale)
        return InsightItem(
            insight: insight, title: copy.title, body: [copy.fact, copy.advice].compactMap(\.self).joined(separator: " "), advice: copy.advice,
            actionTitle: LocalizedText.string("insight.action.\(insight.action.rawValue)", locale: locale), icon: icon(insight.kind),
            coachPrompt: LocalizedText.string("insight.coach.prompt %@", locale: locale, copy.title),
            subject: subject(of: insight, evidence: evidence), picture: picture(of: insight, evidence: evidence, locale: locale)
        )
    }

    // MARK: Text

    private static func copy(for insight: Insight, names: [String: String], locale: Locale) -> Copy {
        func text(_ key: String, _ args: CVarArg...) -> String { LocalizedText.string(key, locale: locale, arguments: args) }
        let payload = insight.payload
        let subject = payload.subjects.first.map { name($0, names: names, locale: locale) } ?? ""
        switch insight.kind {
        case .plateau:
            return Copy(
                title: text("insight.plateau.title %@", subject), fact: text("insight.plateau.weeks %lld", Int(payload.values["weeks"] ?? 6)),
                advice: text("insight.advice.plateau")
            )
        case .progressFast, .progressSlow:
            let own = percent(payload.values["observed_pct"], locale: locale), typical = percent(payload.values["expected_pct"], locale: locale)
            let isSlow = insight.kind == .progressSlow
            return Copy(
                title: text("insight.\(insight.kind.rawValue).title %@", subject), fact: text("insight.progress.fact %@ %@", own, typical),
                advice: isSlow ? text("insight.advice.slow") : nil
            )
        case .neglectedMuscle:
            return Copy(
                title: text("insight.neglected_muscle.title %@", muscleName(insight.subject, locale: locale)),
                fact: text("insight.neglected_muscle.body %@", number(payload.values["weekly_average"], locale: locale))
            )
        case .pushPull:
            let variant = payload.variant == "push_behind" ? "push_behind" : "pull_behind"
            let push = number(payload.values["push_sets"], locale: locale), pull = number(payload.values["pull_sets"], locale: locale)
            return Copy(title: text("insight.push_pull.title.\(variant)"), fact: text("insight.push_pull.body %@ %@", push, pull))
        case .comeback:
            return Copy(title: text("insight.comeback.title"), advice: text("insight.comeback.body %lld", Int(payload.values["days"] ?? 0)))
        case .bodyweightStale:
            return Copy(title: text("insight.bodyweight_stale.title"), advice: text("insight.bodyweight_stale.body %lld", Int(payload.values["days"] ?? 0)))
        case .repRangeStuck:
            let variant = ["strength", "hypertrophy", "endurance"].contains(payload.variant) ? payload.variant : "hypertrophy"
            return Copy(
                title: text("insight.rep_range_stuck.title"),
                fact: text("insight.rep_range_stuck.fact.\(variant) %@", percent(payload.values["share"].map { $0 * 100 }, locale: locale, signed: false)),
                advice: text("insight.advice.reps.\(variant)")
            )
        case .imbalance:
            return imbalance(insight, subject: subject, locale: locale)
        }
    }

    private static let ratioGroups: [String: (String, String)] = [
        "push_pull": ("push", "pull"), "upper_lower": ("upper", "lower"), "squat_deadlift": ("squat", "hinge"),
    ]

    /// The two sides of `ratio_rule.<rule>.<weak>_behind`, the weak one first.
    static func ratioSides(_ variant: String) -> (weak: String, strong: String)? {
        let parts = variant.split(separator: ".").map(String.init)
        guard parts.count == 3, parts[0] == "ratio_rule", let pair = ratioGroups[parts[1]] else { return nil }
        let weak = parts[2].replacingOccurrences(of: "_behind", with: "")
        return (weak, weak == pair.0 ? pair.1 : pair.0)
    }

    /// `ratio_rule.<rule>.<weak>_behind`, `conditional_residual.<lift>.<below|above>_expected`, `left_right.<side>_behind`.
    private static func imbalance(_ insight: Insight, subject: String, locale: Locale) -> Copy {
        func text(_ key: String, _ args: CVarArg...) -> String { LocalizedText.string(key, locale: locale, arguments: args) }
        let variant = insight.payload.variant
        let parts = variant.split(separator: ".").map(String.init)
        if let (weak, strong) = ratioSides(variant) {
            return Copy(
                title: sentence(text("insight.imbalance.ratio.title %@ %@", text("insight.group.\(weak)"), text("insight.group.\(strong)")), locale),
                advice: text("insight.advice.sets")
            )
        }
        if parts.first == "conditional_residual", parts.count == 3 {
            let lift = text("insight.lift.\(parts[1])"), side = parts[2] == "below_expected" ? "below" : "above"
            return Copy(
                title: sentence(text("insight.imbalance.residual.\(side).title %@", lift), locale),
                advice: sentence(text("insight.imbalance.residual.\(side).body %@", lift), locale)
            )
        }
        if parts.first == "left_right" {
            let weak = parts.count == 2 && parts[1].hasPrefix("left") ? "left" : "right"
            return Copy(
                title: text("insight.imbalance.side.title.\(weak) %@", subject),
                fact: text("insight.imbalance.side.fact %@", percent(insight.payload.values["magnitude"].map { $0 * 100 }, locale: locale, signed: false)),
                advice: text("insight.advice.side")
            )
        }
        return Copy(title: text("insight.imbalance.generic.title"), advice: text("insight.imbalance.generic.body"))
    }

    /// In Turkish the lift or the muscles stand first, and their names are stored in lower case.
    static func sentence(_ text: String, _ locale: Locale) -> String {
        text.prefix(1).uppercased(with: locale) + text.dropFirst()
    }

    // MARK: Helpers

    private static func name(_ id: String, names: [String: String], locale: Locale) -> String {
        names[id] ?? Muscle(rawValue: id)?.localizedName(locale: locale) ?? id
    }

    private static func muscleName(_ key: String, locale: Locale) -> String { Muscle(rawValue: key)?.localizedName(locale: locale) ?? key }

    static func number(_ value: Double?, locale: Locale) -> String {
        (value ?? 0).formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }

    /// "+2.3%" for a signed percentage, "86%" for a share.
    static func percent(_ value: Double?, locale: Locale, signed: Bool = true) -> String {
        guard let value else { return "–" }
        // A share needs no decimals; a monthly rate is nothing without them.
        return PercentFormat.text(value, maxFraction: signed ? 1 : 0, signed: signed, locale: locale)
    }

    static func icon(_ kind: InsightKind) -> String {
        switch kind {
        case .imbalance, .pushPull: "arrow.left.arrow.right"
        case .plateau: "pause.circle"
        case .progressFast: "arrow.up.right.circle"
        case .progressSlow: "tortoise"
        case .neglectedMuscle: "exclamationmark.triangle"
        case .comeback: "hand.wave"
        case .bodyweightStale: "scalemass"
        case .repRangeStuck: "repeat"
        }
    }
}
