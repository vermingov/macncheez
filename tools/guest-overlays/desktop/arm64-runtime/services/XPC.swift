// SPDX-License-Identifier: GPL-3.0-or-later
import GuestXPC
import Foundation

// Keep the envelope private to guest peers. Wrapping the value also allows
// scalar Encodable values in property lists.
private struct Outgoing<Value: Encodable>: Encodable { let value: Value }
private struct Incoming<Value: Decodable>: Decodable { let value: Value }
private let payloadKey = "org.macncheez.xpc.plist"
private let syncKey = "org.macncheez.xpc.sync"

private func encode<T: Encodable>(_ value: T, into message: xpc_object_t) throws {
    let bytes = try PropertyListEncoder().encode(Outgoing(value: value))
    bytes.withUnsafeBytes { buffer in
        if let base = buffer.baseAddress { xpc_dictionary_set_data(message, payloadKey, base, buffer.count) }
    }
}

public struct XPCReceivedMessage {
    private let message: xpc_object_t
    init(_ object: xpc_object_t) { message = object }
    public var expectsReply: Bool { xpc_dictionary_expects_reply(message) }
    public var isSync: Bool { xpc_dictionary_get_bool(message, syncKey) }
    public func decode<T: Decodable>(as type: T.Type) throws -> T {
        var count = 0
        guard let bytes = xpc_dictionary_get_data(message, payloadKey, &count), count > 0 else {
            throw XPCRichError(description: "Missing Codable payload")
        }
        let data = Data(bytes: bytes, count: count)
        return try PropertyListDecoder().decode(Incoming<T>.self, from: data).value
    }
}

// Connections deliver events on their own queues. Take a snapshot before
// invoking user handlers so a callback can reenter or cancel its session.
private func synchronized<T>(_ object: xpc_object_t, _ body: () throws -> T) rethrows -> T {
    objc_sync_enter(object)
    defer { objc_sync_exit(object) }
    return try body()
}

private typealias Handler = (XPCReceivedMessage) -> (any Encodable)?
private func receive(_ object: xpc_object_t, from connection: xpc_object_t, handler: Handler?) {
    guard let handler, xpc_get_type(object) == _swift_xpc_type_DICTIONARY() else { return }
    let response = handler(XPCReceivedMessage(object))
    guard let reply = xpc_dictionary_create_reply(object) else { return }
    if let response {
        do { try encode(response, into: reply) }
        catch { xpc_dictionary_set_string(reply, "org.macncheez.xpc.error", "Reply encoding failed") }
    }
    xpc_connection_send_message(connection, reply)
}

public class XPCSession {
    public struct InitializationOptions: OptionSet {
        public let rawValue: UInt64
        public init(rawValue: UInt64) { self.rawValue = rawValue }
        public static var none: Self { [] }
        public static var inactive: Self { Self(rawValue: 1) }
    }
    private let connection: xpc_object_t
    private let queue: OS_dispatch_queue
    private var incoming: Handler?
    private var cancellation: ((XPCRichError) -> Void)?
    private var active = false
    private var stopped = false

    public init(machService: String, targetQueue: OS_dispatch_queue? = nil, options: InitializationOptions = .none,
                cancellationHandler: ((XPCRichError) -> Void)? = nil) throws {
        guard !machService.isEmpty, !machService.utf8.contains(0),
              let peer = mcService(machService, targetQueue, true, 0) else {
            throw XPCRichError(description: "Unable to open Mach service")
        }
        connection = peer
        queue = targetQueue ?? dispatch_get_global_queue(0, 0)
        cancellation = cancellationHandler
        try configure(options)
    }
    public init(xpcService: String, targetQueue: OS_dispatch_queue? = nil, options: InitializationOptions = .none,
                cancellationHandler: ((XPCRichError) -> Void)? = nil) throws {
        guard !xpcService.isEmpty, !xpcService.utf8.contains(0),
              let peer = mcService(xpcService, targetQueue, false, 0) else {
            throw XPCRichError(description: "Unable to open XPC service")
        }
        connection = peer
        queue = targetQueue ?? dispatch_get_global_queue(0, 0)
        cancellation = cancellationHandler
        try configure(options)
    }
    private func configure(_ options: InitializationOptions) throws {
        xpc_connection_set_event_handler(connection) { [weak self] event in
            guard let self else { return }
            if xpc_get_type(event) == _swift_xpc_type_ERROR() {
                if !mcInterrupted(event) { self.finish(XPCRichError(event)) }
            } else {
                receive(event, from: self.connection, handler: synchronized(self.connection) { self.incoming })
            }
        }
        if !options.contains(.inactive) { try activate() }
    }
    public func setIncomingMessageHandler(_ handler: @escaping (XPCReceivedMessage) -> (any Encodable)?) {
        synchronized(connection) { if !stopped { incoming = handler } }
    }
    public func setCancellationHandler(_ handler: @escaping (XPCRichError) -> Void) {
        synchronized(connection) { if !stopped { cancellation = handler } }
    }
    public func activate() throws {
        try synchronized(connection) {
            guard !stopped else { throw XPCRichError(description: "Cancelled session") }
            if !active { active = true; xpc_connection_resume(connection) }
        }
    }
    private func requireActive() throws {
        guard synchronized(connection, { active && !stopped }) else {
            throw XPCRichError(description: "Inactive session")
        }
    }
    public func send(message: XPCDictionary) throws {
        try requireActive()
        xpc_connection_send_message(connection, message._box.object)
    }
    public func send(message: XPCDictionary, replyHandler: @escaping (Result<XPCDictionary, XPCRichError>) -> Void) {
        do { try requireActive() }
        catch { replyHandler(.failure(XPCRichError(description: "Inactive session"))); return }
        xpc_connection_send_message_with_reply(connection, message._box.object, queue) { reply in
            if xpc_get_type(reply) == _swift_xpc_type_DICTIONARY() {
                replyHandler(.success(XPCDictionary(fromXPCObject: reply)))
            } else { replyHandler(.failure(XPCRichError(reply))) }
        }
    }
    public func send<T: Encodable>(_ value: T) throws {
        let message = XPCDictionary()
        try encode(value, into: message._box.object)
        try send(message: message)
    }
    public func send<T: Encodable, U: Decodable>(_ value: T, replyHandler: @escaping (Result<U, Error>) -> Void) throws {
        try requireActive()
        let message = XPCDictionary()
        try encode(value, into: message._box.object)
        send(message: message) { result in
            replyHandler(Result { try XPCReceivedMessage(result.get()._box.object).decode(as: U.self) })
        }
    }
    public func sendSync<T: Encodable, U: Decodable>(_ value: T) throws -> U {
        try requireActive()
        let message = XPCDictionary()
        try encode(value, into: message._box.object)
        xpc_dictionary_set_bool(message._box.object, syncKey, true)
        let reply = xpc_connection_send_message_with_reply_sync(connection, message._box.object)
        guard xpc_get_type(reply) == _swift_xpc_type_DICTIONARY() else { throw XPCRichError(reply) }
        return try XPCReceivedMessage(reply).decode(as: U.self)
    }
    private func finish(_ error: XPCRichError) {
        let handler = synchronized(connection) { () -> ((XPCRichError) -> Void)? in
            guard !stopped else { return nil }
            stopped = true
            let handler = cancellation
            cancellation = nil
            incoming = nil
            return handler
        }
        handler?(error)
    }
    public func cancel(reason: String) {
        finish(XPCRichError(description: reason))
        xpc_connection_cancel(connection)
    }
    deinit { xpc_connection_cancel(connection) }
}

public class XPCListener {
    public struct InitializationOptions: OptionSet {
        public let rawValue: UInt64
        public init(rawValue: UInt64) { self.rawValue = rawValue }
        public static var none: Self { [] }
        public static var inactive: Self { Self(rawValue: 1) }
    }
    public class IncomingSessionRequest {
        public struct Decision {
            fileprivate let handler: Handler?
            fileprivate let reason: String?
        }
        public func reject(reason: String) -> Decision { Decision(handler: nil, reason: reason) }
        public func accept(incomingMessageHandler handler: @escaping (XPCReceivedMessage) -> (any Encodable)?) -> Decision {
            Decision(handler: handler, reason: nil)
        }
    }
    private let listener: xpc_object_t
    private var active = false
    private var stopped = false
    public init(service: String, targetQueue: OS_dispatch_queue? = nil, options: InitializationOptions = .none,
                incomingSessionHandler: @escaping (IncomingSessionRequest) -> IncomingSessionRequest.Decision) throws {
        guard !service.isEmpty, !service.utf8.contains(0),
              let server = mcService(service, targetQueue, true, 1) else {
            throw XPCRichError(description: "Unable to register service")
        }
        listener = server
        xpc_connection_set_event_handler(server) { peer in
            guard xpc_get_type(peer) == _swift_xpc_type_CONNECTION() else { return }
            let decision = incomingSessionHandler(IncomingSessionRequest())
            guard let handler = decision.handler else { xpc_connection_cancel(peer); return }
            xpc_connection_set_event_handler(peer) { message in
                if xpc_get_type(message) == _swift_xpc_type_ERROR() { xpc_connection_cancel(peer) }
                else { receive(message, from: peer, handler: handler) }
            }
            xpc_connection_resume(peer)
        }
        if !options.contains(.inactive) { try activate() }
    }
    public func activate() throws {
        try synchronized(listener) {
            guard !stopped else { throw XPCRichError(description: "Cancelled listener") }
            if !active { active = true; xpc_connection_resume(listener) }
        }
    }
    public func cancel() {
        synchronized(listener) { stopped = true }
        xpc_connection_cancel(listener)
    }
    deinit { cancel() }
}
