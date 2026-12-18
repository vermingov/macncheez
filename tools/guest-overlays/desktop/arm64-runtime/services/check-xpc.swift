// SPDX-License-Identifier: GPL-3.0-or-later
import XPC

@_silgen_name("dispatch_main") private func serve() -> Never

private struct Echo: Codable, Equatable {
    let count: Int
    let label: String
}

@main struct CheckXPC {
    static func main() throws {
        var dictionary = XPCDictionary()
        dictionary["label"] = "value"
        let snapshot = dictionary
        dictionary["label"] = "changed"
        let original: String? = snapshot["label"]
        precondition(original == "value")
        let name = "org.macncheez.check.echo"
        if CommandLine.arguments.last == "serve" {
            let service = try XPCListener(service: name) { request in
                request.accept(incomingMessageHandler: { message in
                    guard message.expectsReply, message.isSync,
                          let input = try? message.decode(as: Echo.self) else { return nil }
                    return Echo(count: input.count + 1, label: input.label)
                })
            }
            withExtendedLifetime(service) { serve() }
        }
        let client = try XPCSession(machService: name, options: .inactive)
        try client.activate()
        let result: Echo = try client.sendSync(Echo(count: 4, label: "æøå"))
        precondition(result == Echo(count: 5, label: "æøå"))
        client.cancel(reason: "complete")
        print("PASS guest XPC dictionary and synchronous Codable exchange")
    }
}
