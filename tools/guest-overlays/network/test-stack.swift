// SPDX-License-Identifier: GPL-3.0-or-later
import GuestNetwork
@_cdecl("makeParameters")
public func makeParameters(_ option: AnyObject) -> NSObject {
    let parameters = NWParameters.tcp
    parameters.defaultProtocolStack.applicationProtocols = [option as! NWProtocolOptions]
    return parameters.nw
}
