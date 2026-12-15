// SPDX-License-Identifier: GPL-3.0-or-later
import GuestTask
import LightweightCodeRequirements

@_cdecl("applyConstraint")
public func applyConstraint(_ task: NSTask, _ name: UnsafePointer<CChar>, _ clear: Int32) -> Int32 {
    do {
        let identity = String(cString: name)
        let requirement = try OnDiskCodeRequirement.allOf {
            SigningIdentifier(identity)
            ValidationCategory.in([.developerID])
        }
        guard task.launchRequirement == nil else { return 1 }
        task.launchRequirement = try LaunchCodeRequirement(requirement)
        guard task.launchRequirement != nil else { return 2 }
        if clear != 0 {
            task.launchRequirement = nil
            guard task.launchRequirement == nil else { return 3 }
        }
        return 0
    } catch { return 4 }
}
