// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import GuestUnits

public enum WeatherCondition: String, CustomStringConvertible {
    case blowingDust, clear, cloudy, foggy, haze, mostlyClear, mostlyCloudy, partlyCloudy, smoky
    case breezy, windy, drizzle, heavyRain, isolatedThunderstorms, rain, sunShowers
    case scatteredThunderstorms, strongStorms, thunderstorms, frigid, hail, hot
    case flurries, sleet, snow, sunFlurries, wintryMix, blizzard, blowingSnow
    case freezingDrizzle, freezingRain, heavySnow, hurricane, tropicalStorm
    public var description: String { rawValue }
}

public enum PressureTrend: String { case rising, falling, steady }
public struct UVIndex {
    public let value: Int
    public init(value: Int) {
        self.value = value
    }
}
public struct Wind {
    public let speed: Measurement<NSUnitSpeed>
    public let direction: Measurement<NSUnitAngle>
    public init(speed: Measurement<NSUnitSpeed>, direction: Measurement<NSUnitAngle>) {
        self.speed = speed
        self.direction = direction
    }
}
public struct SunEvents {
    public let sunrise, sunset: Date?
    public init(sunrise: Date?, sunset: Date?) {
        self.sunrise = sunrise
        self.sunset = sunset
    }
}
public struct MoonEvents {
    public let moonrise, moonset: Date?
    public init(moonrise: Date?, moonset: Date?) {
        self.moonrise = moonrise
        self.moonset = moonset
    }
}
public struct SnowfallAmount {
    public let amount: Measurement<NSUnitLength>
    public init(amount: Measurement<NSUnitLength>) {
        self.amount = amount
    }
}
public struct PrecipitationAmountByType {
    public let rainfall, precipitation: Measurement<NSUnitLength>
    public let snowfallAmount: SnowfallAmount
    public init(rainfall: Measurement<NSUnitLength>, precipitation: Measurement<NSUnitLength>,
                snowfallAmount: SnowfallAmount) {
        self.rainfall = rainfall
        self.precipitation = precipitation
        self.snowfallAmount = snowfallAmount
    }
}
public struct CurrentWeather {
    public let cloudCover, humidity: Double
    public let isDaylight: Bool
    public let visibility: Measurement<NSUnitLength>
    public let temperature, apparentTemperature, dewPoint: Measurement<NSUnitTemperature>
    public let pressure: Measurement<NSUnitPressure>
    public let pressureTrend: PressureTrend
    public let wind: Wind
    public let uvIndex: UVIndex
    public let condition: WeatherCondition
    public init(cloudCover: Double, humidity: Double, isDaylight: Bool,
                visibility: Measurement<NSUnitLength>,
                temperature: Measurement<NSUnitTemperature>,
                apparentTemperature: Measurement<NSUnitTemperature>,
                dewPoint: Measurement<NSUnitTemperature>,
                pressure: Measurement<NSUnitPressure>,
                pressureTrend: PressureTrend, wind: Wind, uvIndex: UVIndex,
                condition: WeatherCondition) {
        self.cloudCover = cloudCover
        self.humidity = humidity
        self.isDaylight = isDaylight
        self.visibility = visibility
        self.temperature = temperature
        self.apparentTemperature = apparentTemperature
        self.dewPoint = dewPoint
        self.pressure = pressure
        self.pressureTrend = pressureTrend
        self.wind = wind
        self.uvIndex = uvIndex
        self.condition = condition
    }
}
public struct DayWeather {
    public let date: Date
    public let condition: WeatherCondition
    public let lowTemperature, highTemperature: Measurement<NSUnitTemperature>
    public let precipitationChance: Double
    public let precipitationAmountByType: PrecipitationAmountByType
    public let sun: SunEvents
    public let moon: MoonEvents
    public let wind: Wind
    public init(date: Date, condition: WeatherCondition,
                lowTemperature: Measurement<NSUnitTemperature>,
                highTemperature: Measurement<NSUnitTemperature>,
                precipitationChance: Double,
                precipitationAmountByType: PrecipitationAmountByType,
                sun: SunEvents, moon: MoonEvents, wind: Wind) {
        self.date = date
        self.condition = condition
        self.lowTemperature = lowTemperature
        self.highTemperature = highTemperature
        self.precipitationChance = precipitationChance
        self.precipitationAmountByType = precipitationAmountByType
        self.sun = sun
        self.moon = moon
        self.wind = wind
    }
}
public struct HourWeather {
    public let date: Date
    public let isDaylight: Bool
    public let temperature, apparentTemperature: Measurement<NSUnitTemperature>
    public let precipitationAmount: Measurement<NSUnitLength>
    public let precipitationChance, humidity: Double
    public let wind: Wind
    public let condition: WeatherCondition
    public init(date: Date, isDaylight: Bool, temperature: Measurement<NSUnitTemperature>,
                apparentTemperature: Measurement<NSUnitTemperature>,
                precipitationAmount: Measurement<NSUnitLength>,
                precipitationChance: Double, humidity: Double, wind: Wind,
                condition: WeatherCondition) {
        self.date = date
        self.isDaylight = isDaylight
        self.temperature = temperature
        self.apparentTemperature = apparentTemperature
        self.precipitationAmount = precipitationAmount
        self.precipitationChance = precipitationChance
        self.humidity = humidity
        self.wind = wind
        self.condition = condition
    }
}
public struct Forecast<Element>: RandomAccessCollection {
    private let entries: [Element]
    public init(_ entries: [Element]) { self.entries = entries }
    public var startIndex: Int { entries.startIndex }
    public var endIndex: Int { entries.endIndex }
    public subscript(position: Int) -> Element { entries[position] }
}
public struct WeatherAttribution {
    public let serviceName: String
    public let legalPageURL, combinedMarkDarkURL, combinedMarkLightURL: URL
    public init(serviceName: String, legalPageURL: URL, combinedMarkDarkURL: URL,
                combinedMarkLightURL: URL) {
        self.serviceName = serviceName
        self.legalPageURL = legalPageURL
        self.combinedMarkDarkURL = combinedMarkDarkURL
        self.combinedMarkLightURL = combinedMarkLightURL
    }
}

// A provider must supply both its data and attribution. Do not send guest
// coordinates to an external service or attribute another source to Apple.
public protocol ForecastSource {
    var attribution: WeatherAttribution { get async throws }
    func current(at location: CLLocation) async throws -> CurrentWeather
    func daily(at location: CLLocation) async throws -> Forecast<DayWeather>
    func hourly(at location: CLLocation) async throws -> Forecast<HourWeather>
}
public enum ForecastError: Error { case noProvider, invalidInterval }
public struct WeatherQuery<T> {
    fileprivate let fetch: (ForecastSource, CLLocation) async throws -> T
    public static var current: WeatherQuery<CurrentWeather> {
        WeatherQuery<CurrentWeather> { try await $0.current(at: $1) }
    }
    public static var daily: WeatherQuery<Forecast<DayWeather>> {
        WeatherQuery<Forecast<DayWeather>> { try await $0.daily(at: $1) }
    }
    public static var hourly: WeatherQuery<Forecast<HourWeather>> {
        WeatherQuery<Forecast<HourWeather>> { try await $0.hourly(at: $1) }
    }
}
extension WeatherQuery where T == Forecast<HourWeather> {
    public static func hourly(startDate: Date, endDate: Date) -> WeatherQuery<T> {
        WeatherQuery { source, location in
            let start = startDate.timeIntervalSince1970
            let end = endDate.timeIntervalSince1970
            guard start < end else { throw ForecastError.invalidInterval }
            let entries = try await source.hourly(at: location)
            return Forecast(entries.filter { (start..<end).contains($0.date.timeIntervalSince1970) })
        }
    }
}
public final class WeatherService {
    private let source: ForecastSource?
    public init() { source = nil }
    public init(source: ForecastSource) { self.source = source }
    public var attribution: WeatherAttribution {
        get async throws {
            guard let source else { throw ForecastError.noProvider }
            return try await source.attribution
        }
    }
    public func weather<T>(for location: CLLocation, including query: WeatherQuery<T>) async throws -> T {
        guard let source else { throw ForecastError.noProvider }
        return try await query.fetch(source, location)
    }
    public func weather<A, B, C>(for location: CLLocation, including a: WeatherQuery<A>,
                                  _ b: WeatherQuery<B>, _ c: WeatherQuery<C>) async throws -> (A, B, C) {
        guard let source else { throw ForecastError.noProvider }
        return try await (a.fetch(source, location), b.fetch(source, location), c.fetch(source, location))
    }
}
