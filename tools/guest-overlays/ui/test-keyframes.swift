// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import UIAdditions

private struct Pair {
    var x: Double
    var y: Double
}
private func near(_ a: Double, _ b: Double, tolerance: Double = 1e-7) {
    precondition(abs(a - b) <= tolerance)
}
private func sequence(_ forward: Bool) -> KeyframeTimeline<Double> {
    KeyframeTimeline(initialValue: -2.0) {
        MoveKeyframe(2.0)
        if forward {
            LinearKeyframe(6.0, duration: 2)
        } else {
            CubicKeyframe(-2.0, duration: 2, startVelocity: 0, endVelocity: 0)
        }
        MoveKeyframe(10.0)
        LinearKeyframe(12.0, duration: 1)
    }
}
@main struct CheckKeyframes {
    static func main() {
        let path = sequence(true)
        near(path.duration, 3)
        near(path.value(time: 0), 2)
        near(path.value(time: 1), 4)
        near(path.value(time: 2), 10)
        near(path.value(time: 2.5), 11)
        near(path.value(progress: 2), 12)
        near(sequence(false).value(time: 0.5), 1.375)
        let pair = KeyframeTimeline(initialValue: Pair(x: 0, y: 1)) {
            KeyframeTrack(\Pair.x) { LinearKeyframe(4.0, duration: 2) }
            KeyframeTrack(\Pair.y) {
                MoveKeyframe(5.0)
                LinearKeyframe(7.0, duration: 1)
            }
        }
        near(pair.duration, 2)
        near(pair.value(progress: 0.25).x, 1)
        near(pair.value(progress: 0.25).y, 6)
        near(pair.value(time: 1.5).y, 7)
        let curve = KeyframeTimeline(initialValue: 0.0) {
            CubicKeyframe(4.0, duration: 1)
            CubicKeyframe(10.0, duration: 1)
            LinearKeyframe(12.0, duration: 1)
        }
        near(curve.value(time: 0.5), 1.375)
        let h = 0.0001
        for (t, speed) in [(1.0, 5.0), (2.0, 2.0)] {
            let derivative = (curve.value(time: t + h) - curve.value(time: t - h)) / (2 * h)
            near(derivative, speed, tolerance: 0.002)
        }
        let eased = KeyframeTimeline(initialValue: 0.0) {
            LinearKeyframe(10.0, duration: 1, timingCurve: .easeIn)
        }
        precondition(eased.value(progress: 0.5) > 0 && eased.value(progress: 0.5) < 5)
        let spring = Spring(duration: 0.5, bounce: 0.2)
        let bounce = KeyframeTimeline(initialValue: 1.0) {
            SpringKeyframe(4.0, spring: spring, startVelocity: 2.0)
        }
        near(bounce.duration, spring.settlingDuration)
        precondition(bounce.duration > 0.1)
        near(bounce.value(time: 0.1), spring.value(fromValue: 1.0, toValue: 4.0, initialVelocity: 2.0, time: 0.1))
        near((bounce.value(time: 1e-7) - 1) / 1e-7, 2, tolerance: 0.001)
        near(bounce.value(progress: 1), 4)
        print("SwiftUI keyframe timelines passed jumps, branches, parallel tracks, tangents, timing curves and springs")
    }
}
