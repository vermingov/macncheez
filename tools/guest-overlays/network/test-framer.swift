// SPDX-License-Identifier: GPL-3.0-or-later
import Network
import GuestNetwork

private typealias Framer = NWProtocolFramer
private var wakeups = 0, outputs = 0, cleaned = 0, stopped = 0, parsed = 0
private final class PassThrough: NWProtocolFramerImplementation {
    static let label = "test-pass"
    required init(framer: Framer.Instance) {}
    func start(framer: Framer.Instance) -> Framer.StartResult {
        framer.scheduleWakeup(wakeupTime: .milliseconds(5))
        return .willMarkReady
    }
    func wakeup(framer: Framer.Instance) {
        framer.passThroughInput()
        framer.passThroughOutput()
        framer.markReady()
    }
    func handleInput(framer: Framer.Instance) -> Int { return 1 }
    func handleOutput(framer: Framer.Instance, message: Framer.Message, messageLength: Int, isComplete: Bool) {
        preconditionFailure("pass-through output reached handler")
    }
    func stop(framer: Framer.Instance) -> Bool { stopped += 1; return true }
    func cleanup(framer: Framer.Instance) { cleaned += 1 }
}

private final class Handshake: NWProtocolFramerImplementation {
    static let label = "test-header"
    required init(framer: Framer.Instance) {}
    func start(framer: Framer.Instance) -> Framer.StartResult {
        precondition(framer.options["prefix"] as? String == "OK")
        framer.scheduleWakeup(wakeupTime: .milliseconds(500))
        framer.scheduleWakeup(wakeupTime: .forever)
        framer.scheduleWakeup(wakeupTime: .milliseconds(10))
        return .willMarkReady
    }
    func wakeup(framer: Framer.Instance) {
        wakeups += 1
        if framer.options["reject"] as? Bool == true {
            framer.markFailed(error: .posix(.EINVAL))
        }
    }
    func handleInput(framer: Framer.Instance) -> Int {
        let ok = framer.parseInput(minimumIncompleteLength: 2, maximumLength: 2) { buffer, _ in
            guard let b = buffer, b.count == 2, b[0] == 79, b[1] == 75 else {
                framer.markFailed(error: nil)
                return 0
            }
            let top = Framer.Definition(implementation: PassThrough.self)
            try! framer.prependApplicationProtocol(options: Framer.Options(definition: top))
            parsed += 1
            return 2
        }
        if ok {
            framer.passThroughInput()
            framer.markReady()
        }
        return 2
    }
    func handleOutput(framer: Framer.Instance, message: Framer.Message, messageLength: Int, isComplete: Bool) {
        precondition(messageLength == 4 && isComplete)
        message["count"] = messageLength
        precondition(message["count"] as? Int == 4)
        do {
            try framer.writeOutputNoCopy(length: messageLength + 1)
            preconditionFailure("oversized write accepted")
        } catch {}
        try! framer.writeOutputNoCopy(length: messageLength)
        framer.passThroughOutput()
        outputs += 1
    }
    func stop(framer: Framer.Instance) -> Bool { stopped += 1; return true }
    func cleanup(framer: Framer.Instance) { cleaned += 1 }
}

@_cdecl("makeOptions")
public func makeOptions(_ reject: Bool) -> AnyObject {
    let d = Framer.Definition(implementation: Handshake.self)
    precondition(d.name == Handshake.label && d == d)
    let o = Framer.Options(definition: d)
    o["prefix"] = "OK"
    o["reject"] = reject
    return o
}

@_cdecl("checkCallbacks")
public func checkCallbacks() -> Bool {
    wakeups == 2 && outputs == 1 && parsed == 1 && cleaned == 3 && stopped == 3
}
