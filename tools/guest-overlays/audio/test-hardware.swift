// SPDX-License-Identifier: GPL-3.0-or-later
import CoreAudio

@main struct CheckHardware {
    static func main() throws {
        let system = AudioHardwareSystem.shared
        guard let input = try system.defaultInputDevice, let output = try system.defaultOutputDevice else {
            preconditionFailure("No default device pair available")
        }
        let inputUID = try input.uid, outputUID = try output.uid
        let incoming = try input.streams.map { try $0.direction }
        let outgoing = try output.streams.map { try $0.direction }
        precondition(incoming.contains(.input) && outgoing.contains(.output))
        let members = inputUID == outputUID ? [inputUID] : [inputUID, outputUID]
        let description: [String: Any] = ["name": "Guest duplex", "uid": "guest.test.duplex",
            "subdevices": members.map { ["uid": $0] }, "master": outputUID, "private": true]
        let aggregate = try system.makeAggregateDevice(description: description)!
        let active = try aggregate.isAlive
        let directions = try aggregate.streams.map { try $0.direction }
        precondition(active && directions.contains(.input) && directions.contains(.output))
        do {
            _ = try system.makeAggregateDevice(description: description)
            preconditionFailure("Accepted duplicate UID")
        } catch {}
        try system.destroyAggregateDevice(aggregate)
        let removed = try aggregate.isAlive
        precondition(!removed)
        do {
            _ = try aggregate.streams
            preconditionFailure("Returned streams after destroy")
        } catch {}
        print("Core Audio queried input and output streams and verified aggregate device lifecycle")
    }
}
