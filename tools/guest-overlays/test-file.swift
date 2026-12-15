// SPDX-License-Identifier: GPL-3.0-or-later
@_cdecl("checkFilePaths")
public func checkFilePaths() -> Int32 {
    let base = URL(filePath: "/tmp", directoryHint: .isDirectory)
    guard base.hasDirectoryPath else { return 1 }
    let file = URL(filePath: "document.txt", directoryHint: .notDirectory, relativeTo: base)
    guard !file.hasDirectoryPath, file.path == "/tmp/document.txt" else { return 2 }
    guard URL(filePath: "/tmp/folder/", directoryHint: .inferFromPath).hasDirectoryPath else { return 3 }
    guard URL(filePath: "/tmp", directoryHint: .checkFileSystem).hasDirectoryPath else { return 4 }
    return 0
}
