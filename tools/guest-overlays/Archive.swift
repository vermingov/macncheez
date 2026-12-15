// SPDX-License-Identifier: GPL-3.0-or-later
extension NSKeyedUnarchiver {
    @nonobjc
    public class func unarchiveTopLevelObjectWithData(_ data: Data) throws -> Any? {
        try decodeArchive(data._bridgeToObjectiveC())
    }
}
