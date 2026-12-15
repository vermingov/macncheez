// SPDX-License-Identifier: GPL-3.0-or-later
extension URL {
    public init(filePath path: String, directoryHint: DirectoryHint = .inferFromPath,
                relativeTo base: URL? = nil) {
        switch directoryHint {
        case .checkFileSystem:
            self.init(fileURLWithPath: path, relativeTo: base)
        case .isDirectory:
            self.init(fileURLWithPath: path, isDirectory: true, relativeTo: base)
        case .notDirectory:
            self.init(fileURLWithPath: path, isDirectory: false, relativeTo: base)
        case .inferFromPath:
            self.init(fileURLWithPath: path, isDirectory: path.hasSuffix("/"), relativeTo: base)
        }
    }
}
