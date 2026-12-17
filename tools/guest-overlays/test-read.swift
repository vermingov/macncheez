// SPDX-License-Identifier: GPL-3.0-or-later
@_cdecl("checkRead")
public func checkRead(_ file: NSFileHandle) -> Int32 {
    do {
        guard try file.read(upToCount: 0) == nil else { return 1 }
        guard let prefix = try file.read(upToCount: 2),
              prefix.withUnsafeBytes({ $0.elementsEqual([3, 10]) }) else { return 2 }
        guard let rest = try file.read(upToCount: 32),
              rest.withUnsafeBytes({ $0.elementsEqual([0, 60, 10, 0, 60]) }) else { return 3 }
        guard try file.read(upToCount: 1) == nil else { return 4 }
    } catch { return 5 }
    file.closeFile()
    do {
        _ = try file.read(upToCount: 1)
        return 6
    } catch { return 0 }
}
