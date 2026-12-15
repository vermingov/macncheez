// SPDX-License-Identifier: GPL-3.0-or-later
import GuestHardware

public enum AudioHardwareDirection: Equatable, Sendable {
    case input, output
}
private enum HardwareError: Error {
    case property(Int32), invalidData, invalidDescription, unavailable, duplicateUID, destroyed
}

public class AudioHardwareObject {
    fileprivate let identifier: UInt32
    fileprivate init(_ id: UInt32) { identifier = id }

    fileprivate func scalar(_ selector: Int) throws -> UInt32 {
        var address = HardwareAddress(selector: UInt32(selector), scope: UInt32(GuestGlobal), element: 0)
        var size: UInt32 = 4
        var value: UInt32 = 0
        let status = AudioObjectGetPropertyData(identifier, &address, 0, nil, &size, &value)
        guard status == 0 else { throw HardwareError.property(status) }
        guard size == 4 else { throw HardwareError.invalidData }
        return value
    }

    fileprivate func objects(_ selector: Int) throws -> [UInt32] {
        var address = HardwareAddress(selector: UInt32(selector), scope: UInt32(GuestGlobal), element: 0)
        var size: UInt32 = 0
        let status = AudioObjectGetPropertyDataSize(identifier, &address, 0, nil, &size)
        guard status == 0 else { throw HardwareError.property(status) }
        guard size % 4 == 0 && size <= 1 << 20 else { throw HardwareError.invalidData }
        if size == 0 { return [] }
        var values = [UInt32](repeating: 0, count: Int(size / 4))
        let result = values.withUnsafeMutableBytes { bytes in
            AudioObjectGetPropertyData(identifier, &address, 0, nil, &size, bytes.baseAddress!)
        }
        guard result == 0 else { throw HardwareError.property(result) }
        guard size % 4 == 0 && Int(size / 4) <= values.count else { throw HardwareError.invalidData }
        return Array(values.prefix(Int(size / 4)))
    }
}

public class AudioHardwareStream: AudioHardwareObject {
    public var direction: AudioHardwareDirection {
        get throws {
            switch try scalar(GuestDirection) {
            case 0: return .output
            case 1: return .input
            default: throw HardwareError.invalidData
            }
        }
    }
}

public class AudioHardwareClock: AudioHardwareObject {
    public var uid: String {
        get throws {
            var result = ""
            let status = readDeviceUID(identifier) { result = String(cString: $0) }
            guard status == 0 else { throw HardwareError.property(status) }
            guard !result.isEmpty else { throw HardwareError.invalidData }
            return result
        }
    }
    public var isAlive: Bool { get throws { try scalar(GuestAlive) != 0 } }
}

public class AudioHardwareDevice: AudioHardwareClock {
    public var streams: [AudioHardwareStream] {
        get throws { try objects(GuestStreams).map(AudioHardwareStream.init) }
    }
}

// A process-local aggregate owns references to actual HAL devices. Keep
// each stream's hardware ID so reads still reach the selected backend.
public class AudioHardwareAggregateDevice: AudioHardwareDevice {
    fileprivate let key: String
    fileprivate let members: [AudioHardwareDevice]

    fileprivate init(uid: String, members: [AudioHardwareDevice]) {
        self.key = uid
        self.members = members
        super.init(0)
    }
    public override var uid: String { get throws { key } }
    public override var isAlive: Bool {
        get throws {
            guard AudioHardwareSystem.shared.contains(self) else { return false }
            return try members.allSatisfy { try $0.isAlive }
        }
    }
    public override var streams: [AudioHardwareStream] {
        get throws {
            guard AudioHardwareSystem.shared.contains(self) else { throw HardwareError.destroyed }
            return try members.flatMap { try $0.streams }
        }
    }
}

public class AudioHardwareSystem: AudioHardwareObject {
    public static let shared = AudioHardwareSystem(UInt32(GuestSystemObject))
    private let lock = NSLock()!
    private var aggregates: [String: AudioHardwareAggregateDevice] = [:]

    private func device(_ selector: Int) throws -> AudioHardwareDevice? {
        let id = try scalar(selector)
        return id == 0 ? nil : AudioHardwareDevice(id)
    }
    public var defaultInputDevice: AudioHardwareDevice? { get throws { try device(GuestDefaultInput) } }
    public var defaultOutputDevice: AudioHardwareDevice? { get throws { try device(GuestDefaultOutput) } }

    fileprivate func contains(_ device: AudioHardwareAggregateDevice) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return aggregates[device.key] === device
    }

    public func makeAggregateDevice(description: [String: Any]) throws -> AudioHardwareAggregateDevice? {
        guard let uid = description["uid"] as? String, !uid.isEmpty,
              let name = description["name"] as? String, !name.isEmpty,
              let list = description["subdevices"] as? [[String: Any]], !list.isEmpty
        else { throw HardwareError.invalidDescription }
        let requested = list.compactMap { $0["uid"] as? String }
        guard Set(requested).count == list.count, !requested.contains(uid) else {
            throw HardwareError.invalidDescription
        }
        if let primary = description["master"] as? String, !requested.contains(primary) {
            throw HardwareError.invalidDescription
        }
        if description["taps"] != nil { throw HardwareError.unavailable }
        var devices: [String: AudioHardwareDevice] = [:]
        for id in try objects(GuestDevices) {
            let item = AudioHardwareDevice(id)
            devices[try item.uid] = item
        }
        guard devices[uid] == nil else { throw HardwareError.duplicateUID }
        let members = try requested.map { id in
            guard let item = devices[id], try item.isAlive else { throw HardwareError.unavailable }
            return item
        }
        let aggregate = AudioHardwareAggregateDevice(uid: uid, members: members)
        lock.lock()
        defer { lock.unlock() }
        guard aggregates[uid] == nil else { throw HardwareError.duplicateUID }
        aggregates[uid] = aggregate
        return aggregate
    }

    public func destroyAggregateDevice(_ device: AudioHardwareAggregateDevice) throws {
        lock.lock()
        defer { lock.unlock() }
        guard aggregates[device.key] === device else { throw HardwareError.destroyed }
        aggregates.removeValue(forKey: device.key)
    }
}
