// SPDX-License-Identifier: GPL-3.0-or-later
@_cdecl("checkTransform")
public func checkTransform(_ identifier: NSString) -> Int32 {
    let source = "Ångström"
    let transform = NSStringTransform(rawValue: identifier)
    guard source.applyingTransform(transform, reverse: false) == "Angstrom" else { return 1 }
    guard source.dropFirst().applyingTransform(transform, reverse: false) == "ngstrom" else { return 2 }
    return 0
}
