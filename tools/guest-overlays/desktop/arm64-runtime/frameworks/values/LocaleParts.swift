// SPDX-License-Identifier: GPL-3.0-or-later
extension Locale.Language {
    public var script: Locale.Script? { components.script }
}

extension Locale {
    private func keyword(_ name: String) -> String? {
        let sections = identifier.split(separator: "@", maxSplits: 1)
        guard sections.count == 2 else { return nil }
        for item in sections[1].split(separator: ";") {
            let pair = item.split(separator: "=", maxSplits: 1)
            if pair.count == 2 && pair[0] == name { return String(pair[1]) }
        }
        return nil
    }
    public var firstDayOfWeek: Weekday {
        if let fw = keyword("fw"), let weekday = Weekday(rawValue: fw) { return weekday }
        let days: [Weekday] = [.sunday,.monday,.tuesday,.wednesday,.thursday,.friday,.saturday]
        return days[(calendar.firstWeekday + 6) % 7]
    }
    public var measurementSystem: MeasurementSystem {
        if let override = keyword("measure") { return MeasurementSystem(override) }
        if regionCode == "GB" { return MeasurementSystem("uksystem") }
        return MeasurementSystem(usesMetricSystem ? "metric" : "ussystem")
    }
    public var collation: Collation { Collation(collationIdentifier ?? "standard") }
    public var subdivision: Subdivision? { keyword("sd").map { Subdivision($0) } }
    public var variant: Variant? { (keyword("va") ?? variantCode).map { Variant($0) } }
    public init(languageComponents: Language.Components) {
        self.init(identifier: languageComponents.identifier)
    }
    public struct Components {
        public var languageComponents: Language.Components
        public var calendar: Calendar.Identifier?
        public var collation: Collation?
        public var currency: Currency?
        public var numberingSystem: NumberingSystem?
        public var firstDayOfWeek: Weekday?
        public var hourCycle: HourCycle?
        public var measurementSystem: MeasurementSystem?
        public var region: Region?
        public var subdivision: Subdivision?
        public var timeZone: TimeZone?
        public var variant: Variant?
        public init(locale: Locale) {
            languageComponents = Language.Components(languageCode: locale.languageCode.map { LanguageCode($0) },
                script: locale.scriptCode.map { Script($0) }, region: locale.regionCode.map { Region($0) })
            calendar = locale.calendar.identifier
            collation = locale.collation
            currency = locale.currencyCode.map { Currency($0) }
            firstDayOfWeek = locale.firstDayOfWeek
            measurementSystem = locale.measurementSystem
            subdivision = locale.subdivision
            variant = locale.variant
            numberingSystem = locale.keyword("numbers").map { NumberingSystem($0) }
            hourCycle = locale.keyword("hours").flatMap { HourCycle(rawValue: $0) }
            timeZone = locale.keyword("timezone").flatMap { TimeZone(identifier: $0) }
        }
    }
    public init(components c: Components) {
        var entries = [String]()
        func add(_ key: String, _ value: String?) {
            if let value, !value.isEmpty && !value.contains(";") && !value.contains("@") {
                entries.append(key + "=" + value)
            }
        }
        if let calendar = c.calendar {
            switch calendar {
            case .gregorian: add("calendar","gregorian")
            case .islamicCivil: add("calendar","islamic-civil")
            case .islamicTabular: add("calendar","islamic-tbla")
            case .islamicUmmAlQura: add("calendar","islamic-umalqura")
            case .republicOfChina: add("calendar","roc")
            case .ethiopicAmeteMihret: add("calendar","ethiopic")
            case .ethiopicAmeteAlem: add("calendar","ethiopic-amete-alem")
            default: add("calendar",String(describing: calendar))
            }
        }
        add("collation", c.collation?.identifier)
        add("currency", c.currency?.identifier)
        add("numbers", c.numberingSystem?.identifier)
        add("fw", c.firstDayOfWeek?.rawValue)
        add("hours", c.hourCycle?.rawValue)
        add("measure", c.measurementSystem?.identifier)
        if let region = c.region { add("rg", region.identifier.lowercased() + "zzzz") }
        add("sd", c.subdivision?.identifier)
        add("timezone", c.timeZone?.identifier)
        add("va", c.variant?.identifier)
        let suffix = entries.isEmpty ? "" : "@" + entries.joined(separator: ";")
        self.init(identifier: c.languageComponents.identifier + suffix)
    }
}
