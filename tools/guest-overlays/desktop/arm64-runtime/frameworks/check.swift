// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import WeatherKit
import AppIntents

import Accelerate
import QuartzCore

private func checkDSP() {
    var window = [Float](repeating: 0, count: 8)
    vDSP.formWindow(usingSequence: .hanningDenormalized, result: &window)
    precondition(window[0] == 0 && window[2] == 0.5 && window[4] == 1)
    let plan = vDSP.FFT(log2n: 3, radix: .radix2, ofType: DSPSplitComplex.self)!
    var evens: [Float] = [1, 0, 0, 0], odds: [Float] = [0, 0, 0, 0]
    evens.withUnsafeMutableBufferPointer { a in
        odds.withUnsafeMutableBufferPointer { b in
            var packed = DSPSplitComplex(realp: a.baseAddress!, imagp: b.baseAddress!)
            plan.forward(input: packed, output: &packed)
        }
    }
    precondition(evens == [2,2,2,2] && odds == [2,0,0,0])
    let _ = CATransform3D()._bridgeToObjectiveC()
    print("Accelerate window, packed FFT and QuartzCore boxing passed")
}

struct LaunchTest: AppIntent {
    static var title: LocalizedStringResource { LocalizedStringResource(stringLiteral: "Test") }
    func perform() async throws -> some IntentResult { .result() }
}
@main struct Check {
    static func main() {
        checkDSP()
        let sun = SunEvents(sunrise: nil, sunset: Date(timeIntervalSince1970: 3600))
        precondition(sun.sunrise == nil && sun.sunset?.timeIntervalSince1970 == 3600)
        precondition(UVIndex(value: 3).value == 3)
        let series = Forecast([WeatherCondition.clear, .cloudy, .snow])
        precondition(series.count == 3 && Array(series.dropFirst()) == [.cloudy, .snow])
        precondition(series[0].description == "clear" && PressureTrend.rising.rawValue == "rising")
        let start = Date(timeIntervalSince1970: 100)
        let end = Date(timeIntervalSince1970: 3700)
        let _ = WeatherQuery<Forecast<HourWeather>>.hourly(startDate: start, endDate: end)
        let _ = WeatherService()
        print("WeatherKit forecast indexing and query construction passed")
        let parameter = IntentParameter(wrappedValue: "example")
        parameter.wrappedValue = "edited"
        precondition(parameter.wrappedValue == "edited")
        precondition(LaunchTest.isDiscoverable && !LaunchTest.openAppWhenRun)
        precondition(!LaunchTest.persistentIdentifier.isEmpty)
        let _ = LaunchTest.title
        print("AppIntents parameters and intent metadata passed")
    }
}
