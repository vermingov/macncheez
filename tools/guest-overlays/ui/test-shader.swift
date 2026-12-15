// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import GuestShaders
import UIAdditions
import _Concurrency

@main struct CheckShader {
    static func main() async throws {
        let library = ShaderLibrary(url: URL(fileURLWithPath: CommandLine.arguments[1]))
        let function = library.fragment_light
        let first = try function.resolve()
        let second = try function.resolve()
        precondition(first === second && shaderStage(first) == 2)
        let vertex = try library.vertex_project.resolve()
        precondition(shaderStage(vertex) == 1)
        let shader = function(._float(0.5), ._float3(1, 0.25, 0))
        precondition(shader.arguments[0].components == [0.5])
        precondition(shader.arguments[1].components == [1, 0.25, 0])
        do {
            try await shader.compile(as: .layerEffect)
            preconditionFailure("Accepted an unstitched fragment as a layer effect")
        } catch ShaderError.incompatibleStage {}
        do {
            try await library.absent().compile(as: .layerEffect)
            preconditionFailure("Missing shader reported success")
        } catch ShaderError.missingFunction(let name) { precondition(name == "absent") }
        if CommandLine.arguments.count > 2 {
            let layer = ShaderLibrary(url: URL(fileURLWithPath: CommandLine.arguments[2]))
            try await layer.tint(._float(0), ._float3(1, 1, 1)).compile(as: .layerEffect)
        }
        print("SwiftUI loaded Metal vertex and fragment functions, cached references and rejected invalid layer effects")
    }
}
