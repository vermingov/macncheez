// SPDX-License-Identifier: GPL-3.0-or-later
// Non-primary test declarations. The installed Swift Network overlay
// provides the factory and the protocol stack setter.
import GuestNetwork
@_objcRuntimeName(_TtC7Network13_NWParameters)
public final class NWParameters {
    let nw: NSObject
    public static var tcp: NWParameters { NWParameters() }
    public class ProtocolStack {
        public var applicationProtocols: [NWProtocolOptions] = []
    }
    public var defaultProtocolStack: ProtocolStack { ProtocolStack() }
    private init() { nw = NSObject() }
}
