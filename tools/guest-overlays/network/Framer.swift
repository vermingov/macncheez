// SPDX-License-Identifier: GPL-3.0-or-later
import GuestNetwork
import Darwin

public protocol NWProtocolFramerImplementation: AnyObject {
    static var label: String { get }
    init(framer: NWProtocolFramer.Instance)
    func start(framer: NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult
    func handleInput(framer: NWProtocolFramer.Instance) -> Int
    func handleOutput(framer: NWProtocolFramer.Instance, message: NWProtocolFramer.Message,
                      messageLength: Int, isComplete: Bool)
    func wakeup(framer: NWProtocolFramer.Instance)
    func stop(framer: NWProtocolFramer.Instance) -> Bool
    func cleanup(framer: NWProtocolFramer.Instance)
}

private final class OptionValue {
    let value: Any
    init(_ value: Any) { self.value = value }
}

public class NWProtocolFramer: NWProtocol {
    public enum StartResult { case ready, willMarkReady }

    public class Definition: NWProtocolDefinition {
        public override var debugDescription: String { name }
        public init(implementation: NWProtocolFramerImplementation.Type) {
            let label = implementation.label
            let definition = nw_framer_create_definition(label, 0) { raw in
                let instance = Instance(raw)
                let handler = implementation.init(framer: instance)
                nw_framer_set_input_handler(raw) { _ in handler.handleInput(framer: instance) }
                nw_framer_set_output_handler(raw) { _, message, length, complete in
                    handler.handleOutput(framer: instance, message: Message(message),
                                         messageLength: length, isComplete: complete)
                }
                nw_framer_set_wakeup_handler(raw) { _ in handler.wakeup(framer: instance) }
                nw_framer_set_stop_handler(raw) { _ in handler.stop(framer: instance) }
                nw_framer_set_cleanup_handler(raw) { _ in handler.cleanup(framer: instance) }
                switch handler.start(framer: instance) {
                case .ready: return 1
                case .willMarkReady: return 2
                }
            }
            super.init(definition, label)
        }
    }

    public class Options: NWProtocolOptions {
        public init(definition: Definition) {
            super.init(nw_framer_create_options(definition.nw))
        }
        internal override init(_ raw: nw_protocol_options_t) { super.init(raw) }
        public subscript(key: String) -> Any? {
            get { (darling_get_option(nw, key) as? OptionValue)?.value }
            set { darling_store_option(nw, key, newValue.map(OptionValue.init)) }
        }
    }

    public class Message: NWProtocolMetadata {
        public init(definition: Definition) {
            super.init(nw_framer_protocol_create_message(definition.nw))
        }
        public init(instance: Instance) {
            super.init(nw_framer_message_create(instance.raw))
        }
        internal override init(_ raw: nw_protocol_metadata_t) { super.init(raw) }
        public subscript(key: String) -> Any? {
            get { (darling_get_option(nw, key) as? OptionValue)?.value }
            set { darling_store_option(nw, key, newValue.map(OptionValue.init)) }
        }
    }

    public final class Instance {
        fileprivate let raw: nw_framer_t
        fileprivate init(_ raw: nw_framer_t) { self.raw = raw }
        public var options: Options { Options(nw_framer_copy_options(raw)) }
        public enum WakeupTime { case milliseconds(UInt64), forever }
        public func scheduleWakeup(wakeupTime: WakeupTime) {
            switch wakeupTime {
            case .milliseconds(let count): nw_framer_schedule_wakeup(raw, count)
            case .forever: nw_framer_schedule_wakeup(raw, UInt64.max)
            }
        }
        public func markReady() { nw_framer_mark_ready(raw) }
        public func markFailed(error: NWError?) {
            switch error {
            case .posix(let code): darling_framer_failed(raw, 1, code.rawValue)
            case .dns(let code): darling_framer_failed(raw, 2, code)
            case .tls(let code): darling_framer_failed(raw, 3, code)
            case nil: nw_framer_mark_failed_with_error(raw, 0)
            }
        }
        public func passThroughInput() { nw_framer_pass_through_input(raw) }
        public func passThroughOutput() { nw_framer_pass_through_output(raw) }
        public func prependApplicationProtocol(options: NWProtocolOptions) throws {
            if !nw_framer_prepend_application_protocol(raw, options.nw) { throw NWError.posix(.ENOTSUP) }
        }
        public func writeOutputNoCopy(length: Int) throws {
            guard length >= 0, nw_framer_write_output_no_copy(raw, length) else {
                throw NWError.posix(.EINVAL)
            }
        }
        public func parseInput(minimumIncompleteLength: Int, maximumLength: Int,
                               parse: (UnsafeMutableRawBufferPointer?, Bool) -> Int) -> Bool {
            guard minimumIncompleteLength >= 0, maximumLength >= minimumIncompleteLength else { return false }
            return nw_framer_parse_input(raw, minimumIncompleteLength, maximumLength, nil) { ptr, n, complete in
                parse(ptr.map { UnsafeMutableRawBufferPointer(start: $0, count: n) }, complete)
            }
        }
    }
}
