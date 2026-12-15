// SPDX-License-Identifier: GPL-3.0-or-later
import _Concurrency

@_silgen_name("finishTransferTest")
private func finish(_ bytes: NSData?, _ status: Int32)

@_cdecl("checkTransfer")
public func checkTransfer(_ session: NSURLSession, _ request: NSURLRequest, _ missing: NSURLRequest) {
    Task.detached {
        do {
            let input = URLRequest._unconditionallyBridgeFromObjectiveC(request)
            let (bytes, _) = try await session.data(for: input)
            do {
                let absent = URLRequest._unconditionallyBridgeFromObjectiveC(missing)
                _ = try await session.data(for: absent)
                finish(nil, 2)
            } catch {
                finish(bytes._bridgeToObjectiveC(), 0)
            }
        } catch { finish(nil, 1) }
    }
}
