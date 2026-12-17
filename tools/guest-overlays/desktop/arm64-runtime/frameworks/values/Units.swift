// SPDX-License-Identifier: GPL-3.0-or-later
public struct MeasurementFormatUnitUsage<UnitType: NSDimension> {
    fileprivate enum Kind { case standard, weather }
    fileprivate let kind: Kind
    public static var general: Self { .init(kind: .standard) }
}
extension MeasurementFormatUnitUsage where UnitType == NSUnitTemperature {
    public static var weather: MeasurementFormatUnitUsage<NSUnitTemperature> { .init(kind: .weather) }
}

// CLDR unitPreferences, category temperature, usage default and weather.
// https://github.com/unicode-org/cldr/blob/main/common/supplemental/units.xml
private func preferredTemperature(_ locale: Locale, weather: Bool) -> NSUnitTemperature {
    let parts = locale.identifier.split { $0 == "-" || $0 == "_" || $0 == "@" }
    let region = parts.dropFirst().first { $0.count == 2 || $0.count == 3 }?.uppercased() ?? ""
    let fahrenheit = weather ? ["BS","BZ","KY","PR","PW","US"].contains(region) : region == "US"
    return fahrenheit ? NSUnitTemperature.fahrenheit : NSUnitTemperature.celsius
}
extension NSUnitTemperature {
    public convenience init(forLocale locale: Locale, usage: MeasurementFormatUnitUsage<NSUnitTemperature>) {
        let unit = preferredTemperature(locale, weather: usage.kind == .weather)
        self.init(symbol: unit.symbol, converter: unit.converter)
    }
}
extension NSDimension {
    public convenience init(forLocale locale: Locale) {
        let unit: NSDimension
        if Self.self == NSUnitTemperature.self {
            unit = preferredTemperature(locale, weather: false)
        } else {
            unit = Self.baseUnit()
        }
        self.init(symbol: unit.symbol, converter: unit.converter)
    }
}
