// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import GuestPreferences
import GuestShaders
import _Concurrency

@dynamicMemberLookup
public struct ShaderLibrary {
    fileprivate let storage: DarlingShaderLibrary
    public init(url: URL) {
        storage = DarlingShaderLibrary(url: url._bridgeToObjectiveC())
    }
    public subscript(dynamicMember name: String) -> ShaderFunction {
        ShaderFunction(library: self, name: name)
    }
}

@dynamicCallable
public struct ShaderFunction {
    public let library: ShaderLibrary
    public let name: String

    public init(library: ShaderLibrary, name: String) {
        self.library = library
        self.name = name
    }

    public func dynamicallyCall(withArguments arguments: [Shader.Argument]) -> Shader {
        Shader(function: self, arguments: arguments)
    }

    package func resolve() throws -> AnyObject {
        var status: Int32 = 0
        if let function = library.storage.function(preferenceString(name), status: &status) {
            return function as AnyObject
        }
        switch status {
        case 1: throw ShaderError.noDevice
        case 2: throw ShaderError.libraryUnavailable
        default: throw ShaderError.missingFunction(name)
        }
    }
}

package enum ShaderError: Error {
    case noDevice, libraryUnavailable, missingFunction(String), incompatibleStage
}

public struct Shader {
    public struct Argument {
        package let components: [Float]
        public static func _float(_ x: Float) -> Self { Self(components: [x]) }
        public static func _float3(_ x: Float, _ y: Float, _ z: Float) -> Self {
            Self(components: [x, y, z])
        }
    }
    public struct UsageType {
        private enum Kind { case layer }
        private let kind: Kind
        public static var layerEffect: Self { Self(kind: .layer) }
    }
    public let function: ShaderFunction
    public let arguments: [Argument]
    public init(function: ShaderFunction, arguments: [Argument]) {
        self.function = function
        self.arguments = arguments
    }
    public func compile(as usage: UsageType) async throws {
        let handle = try function.resolve()
        // The translated function stays cached on its library. Ordinary
        // vertex, fragment and kernel entry points cannot be stitched.
        guard shaderStage(handle) == 5 else { throw ShaderError.incompatibleStage }
    }
}
