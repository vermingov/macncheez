// SPDX-License-Identifier: GPL-3.0-or-later
@_cdecl("checkWrite")
public func checkWrite(_ file: NSFileHandle) -> Int32 {
    let bytes: [UInt8] = [3, 10, 0, 60]
    do {
        try file.write(contentsOf: bytes)
        try file.write(contentsOf: bytes[1...])
    } catch { return 1 }
    file.closeFile()
    do {
        try file.write(contentsOf: bytes)
        return 2
    } catch { return 0 }
}
