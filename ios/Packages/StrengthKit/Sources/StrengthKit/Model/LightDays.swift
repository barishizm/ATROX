import Foundation

/// Programs that repeat a lift within the week usually make one day lighter. Session by session the estimated 1RM then
/// jumps up and down by more than months of progress are worth, and the plateau test sees nothing but noise: in a
/// simulation with a light day at 85 % it called a lifter who gains 5 % a month stalled every time.
extension ProgressAnalyzer {
    /// How far below the best session within a week a session has to be to count as a light day.
    static let lightDayGap = 0.10
    /// Light days this close in relative size are the same kind of day (a medium and a light day are not).
    static let lightDayTolerance = 0.05

    /// The sessions with light days raised to what the heavy day would have been. Each is divided by the usual size of
    /// that kind of day, so a light day that goes up still goes up, and one good heavy day counts once.
    static func levelingLightDays(_ sessions: [Session]) -> [Session] {
        let ratios = sessions.map { session -> Double in
            let best = sessions.lazy.filter { abs($0.day - session.day) < daysPerWeek }.map(\.e1rmKg).max() ?? session.e1rmKg
            return best > 0 ? session.e1rmKg / best : 1
        }
        let light = ratios.filter { $0 <= 1 - lightDayGap }
        guard !light.isEmpty else { return sessions }
        return zip(sessions, ratios).map { session, ratio in
            guard ratio <= 1 - lightDayGap else { return session }
            let usual = median(light.filter { abs($0 - ratio) <= lightDayTolerance })
            return Session(day: session.day, e1rmKg: session.e1rmKg / usual)
        }
    }

    /// `plateau` for training as it is really done, light days included.
    public func plateauAcrossDays(_ sessions: [Session]) -> Plateau {
        plateau(Self.levelingLightDays(Self.clean(sessions)))
    }
}
