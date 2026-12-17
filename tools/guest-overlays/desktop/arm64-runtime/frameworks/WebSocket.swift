// SPDX-License-Identifier: GPL-3.0-or-later
private enum WebSocketError: Error { case invalidMessage }
extension NSURLSessionWebSocketTask {
    public enum Message {
        case data(Data)
        case string(String)
    }
    public func send(_ message: Message, completionHandler: @escaping (Error?) -> Void) {
        let outgoing: NSURLSessionWebSocketMessage
        switch message {
        case .data(let data): outgoing = NSURLSessionWebSocketMessage(data: data._bridgeToObjectiveC())
        case .string(let text): outgoing = NSURLSessionWebSocketMessage(string: text._bridgeToObjectiveC())
        }
        guestSend(outgoing) { error in
            if let error { completionHandler(_convertNSErrorToError(error)) }
            else { completionHandler(nil) }
        }
    }
    public func receive(completionHandler: @escaping (Result<Message, Error>) -> Void) {
        guestReceive { message, error in
            if let error {
                completionHandler(.failure(_convertNSErrorToError(error)))
            } else if let bytes = message?.data {
                completionHandler(.success(.data(Data._unconditionallyBridgeFromObjectiveC(bytes))))
            } else if let text = message?.string {
                completionHandler(.success(.string(String(text))))
            } else {
                completionHandler(.failure(WebSocketError.invalidMessage))
            }
        }
    }
}
