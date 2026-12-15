// SPDX-License-Identifier: GPL-3.0-or-later
import GuestSigning
import GuestTask

private final class StoredConstraint {
    let value: LaunchCodeRequirement
    init(_ value: LaunchCodeRequirement) { self.value = value }
}

extension NSTask {
    public var launchRequirement: LaunchCodeRequirement? {
        get { (taskConstraint(self) as? StoredConstraint)?.value }
        set {
            guard let value = newValue else {
                setTaskCheck(self, nil, nil)
                return
            }
            setTaskCheck(self, StoredConstraint(value)) { code in
                let result = SecStaticCodeCheckValidityWithOnDiskRequirement(
                    code: code, flags: [], requirement: value.requirement)
                return result.signatureIsValid && result.requirementMatched ? 1 : 0
            }
        }
    }
}
