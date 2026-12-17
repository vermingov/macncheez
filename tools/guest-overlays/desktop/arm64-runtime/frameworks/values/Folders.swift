// SPDX-License-Identifier: GPL-3.0-or-later
extension URL {
    private static func userFolder(_ component: String) -> URL {
        let home = String(NSHomeDirectory())
        let path = component.isEmpty ? home : home + "/" + component
        return URL(fileURLWithPath: path, isDirectory: true)
    }
    public static var homeDirectory: URL { userFolder("") }
    public static var desktopDirectory: URL { userFolder("Desktop") }
    public static var cachesDirectory: URL { userFolder("Library/Caches") }
    public static var applicationSupportDirectory: URL { userFolder("Library/Application Support") }
    public static var libraryDirectory: URL { userFolder("Library") }

    public init(resolvingAliasFileAt url: __shared URL, options: BookmarkResolutionOptions = []) throws {
        self = URL._unconditionallyBridgeFromObjectiveC(try NSURL.mcResolveAlias(url._bridgeToObjectiveC(), options: options))
    }
}
