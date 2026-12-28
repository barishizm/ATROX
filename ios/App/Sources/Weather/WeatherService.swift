import CoreLocation
import DataKit
import Foundation
import WeatherKit

enum WeatherAnswer: Equatable, Sendable {
    case weather(WaterPlanner.Weather)
    /// The person said no to the location, now or earlier.
    case denied
    /// No signal, no place, or Apple Weather did not answer.
    case unavailable
}

/// Today's weather where the person is.
protocol DayWeatherService: Sendable {
    /// `asking`: the location permission may be asked for. Without it nothing appears on screen.
    func today(asking: Bool) async -> WeatherAnswer
}

/// Apple Weather for a rough location. The location goes to Apple Weather only and is not kept.
struct AppleDayWeather: DayWeatherService {
    /// The location was never asked for.
    static var isUndecided: Bool { CLLocationManager().authorizationStatus == .notDetermined }
    static var isRefused: Bool { [.denied, .restricted].contains(CLLocationManager().authorizationStatus) }

    private static let patience: Duration = .seconds(20)

    func today(asking: Bool) async -> WeatherAnswer {
        switch CLLocationManager().authorizationStatus {
        case .denied, .restricted: return .denied
        case .notDetermined where !asking: return .unavailable
        default: break
        }
        guard let location = await Self.location() else {
            return CLLocationManager().authorizationStatus == .denied ? .denied : .unavailable
        }
        do {
            let forecast = try await WeatherKit.WeatherService.shared.weather(for: location, including: .daily)
            guard let day = forecast.first(where: { Calendar.current.isDateInToday($0.date) }) ?? forecast.first else { return .unavailable }
            let mean = (day.highTemperature.converted(to: .celsius).value + day.lowTemperature.converted(to: .celsius).value) / 2
            return .weather(.init(celsius: mean, humidityPct: (day.maximumHumidity + day.minimumHumidity) / 2 * 100))
        } catch {
            Log.app.error("Weather failed: \(error)")
            return .unavailable
        }
    }

    private static func location() async -> CLLocation? {
        await withTaskGroup(of: CLLocation?.self) { group in
            group.addTask {
                // Holding the session is what asks for the permission.
                let session = CLServiceSession(authorization: .whenInUse)
                defer { session.invalidate() }
                do {
                    for try await update in CLLocationUpdate.liveUpdates() {
                        if let location = update.location { return location }
                        if update.authorizationDenied || update.authorizationDeniedGlobally || update.authorizationRestricted { return nil }
                    }
                } catch {
                    Log.app.error("Location failed: \(error)")
                }
                return nil
            }
            group.addTask {
                // The permission sheet may stay open for as long as the person likes; only the search for a place has a limit.
                while !Task.isCancelled, CLLocationManager().authorizationStatus == .notDetermined {
                    try? await Task.sleep(for: .milliseconds(500))
                }
                try? await Task.sleep(for: patience)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}

#if DEBUG
/// `-debug-weather`: a hot, humid day without a location or Apple Weather, which the Simulator may not have.
struct ScriptedDayWeather: DayWeatherService {
    static let isOn = ProcessInfo.processInfo.arguments.contains("-debug-weather")
    func today(asking: Bool) async -> WeatherAnswer { .weather(.init(celsius: 29, humidityPct: 60)) }
}
#endif
