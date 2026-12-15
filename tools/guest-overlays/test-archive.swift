// SPDX-License-Identifier: GPL-3.0-or-later
@_cdecl("checkArchive")
public func checkArchive(_ blob: NSData, _ invalid: NSData) -> Int32 {
    do {
        let root = try NSKeyedUnarchiver.unarchiveTopLevelObjectWithData(Data(referencing: blob))
        guard let value = root as? NSData, value.length() == 3 else { return 1 }
        let bytes = value.bytes().assumingMemoryBound(to: UInt8.self)
        guard bytes[0] == 7, bytes[1] == 0, bytes[2] == 6 else { return 2 }
    } catch { return 3 }
    do {
        _ = try NSKeyedUnarchiver.unarchiveTopLevelObjectWithData(Data(referencing: invalid))
        return 4
    } catch { return 0 }
}
