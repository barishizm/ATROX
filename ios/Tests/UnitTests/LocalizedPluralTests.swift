import Foundation
import Testing

@testable import ATROX

/// Strings whose Turkish form had to be reshaped for the localization audit still read right.
struct LocalizedPluralTests {
    private func format(_ key: String, language: String, _ arguments: CVarArg...) throws -> String {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        let format = bundle.localizedString(forKey: key, value: nil, table: nil)
        return String(format: format, locale: Locale(identifier: language), arguments: arguments)
    }

    @Test func pointsToTheNextLevel() throws {
        #expect(try format("profile.level.toNext %lld %@", language: "en", 1, "Bronze") == "1 point to Bronze")
        #expect(try format("profile.level.toNext %lld %@", language: "en", 5, "Bronze") == "5 points to Bronze")
        #expect(try format("profile.level.toNext %lld %@", language: "tr", 5, "Bronz") == "Bronz için 5 puan")
    }

    @Test func rewardCountsUseTheirPluralForms() throws {
        #expect(try format("rewards.streak.longest %lld", language: "en", 1) == "Longest: 1 day")
        #expect(try format("rewards.streak.longest %lld", language: "en", 4) == "Longest: 4 days")
        #expect(try format("rewards.line.water %lld", language: "en", 1) == "About 1 more glass of water to go.")
        #expect(try format("rewards.streak.longest %lld", language: "tr", 4) == "En uzun: 4 gün")
    }
}
