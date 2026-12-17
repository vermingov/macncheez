// SPDX-License-Identifier: GPL-3.0-or-later
extension NSURLResourceKey: Hashable {
    public func hash(into hasher: inout Hasher) { hasher.combine(rawValue.hash()) }
    public static func ==(a: NSURLResourceKey, b: NSURLResourceKey) -> Bool {
        a.rawValue.isEqual(to: b.rawValue) != 0
    }
}
extension URLResourceValues {
    public var isApplication: Bool? {
        (allValues[.isApplicationKey] as? NSNumber).map { $0.boolValue != 0 }
    }
    public var ubiquitousItemUploadingError: NSError? {
        allValues[.ubiquitousItemUploadingErrorKey] as? NSError
    }
    public var ubiquitousItemDownloadingStatus: URLUbiquitousItemDownloadingStatus? {
        guard let value = allValues[.ubiquitousItemDownloadingStatusKey] as? NSString else { return nil }
        return URLUbiquitousItemDownloadingStatus(rawValue: value)
    }
}
