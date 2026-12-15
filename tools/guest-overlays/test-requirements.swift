// SPDX-License-Identifier: GPL-3.0-or-later
import GuestSigning
import LightweightCodeRequirements

private struct Unknown: OnDiskConstraint {}

@_cdecl("checkRequirements")
public func checkRequirements(_ code: SecStaticCode, _ expected: UnsafePointer<CChar>,
                              _ signedBundle: Int32) -> Int32 {
    let identity = String(cString: expected)
    do {
        let single = try OnDiskCodeRequirement.allOf { SigningIdentifier(identity) }
        let result = SecStaticCodeCheckValidityWithOnDiskRequirement(
            code: code, flags: [], requirement: single)
        if signedBundle == 0 {
            return !result.signatureIsValid && !result.requirementMatched && result.failureReason != 0 ? 0 : 1
        }
        guard result.signatureIsValid, result.requirementMatched, result.failureReason == 0 else { return 2 }
        let mismatch = try OnDiskCodeRequirement.allOf { SigningIdentifier(identity + ".other") }
        let rejected = SecStaticCodeCheckValidityWithOnDiskRequirement(
            code: code, flags: [], requirement: mismatch)
        guard rejected.signatureIsValid, !rejected.requirementMatched, rejected.failureReason != 0 else { return 3 }
        let pair = try OnDiskCodeRequirement.allOf {
            SigningIdentifier(identity)
            TeamIdentifier("UNRELATED-TEAM")
        }
        let differentTeam = SecStaticCodeCheckValidityWithOnDiskRequirement(
            code: code, flags: [], requirement: pair)
        guard differentTeam.signatureIsValid, !differentTeam.requirementMatched else { return 4 }
        do {
            _ = try OnDiskCodeRequirement.allOf {
                SigningIdentifier(identity)
                SigningIdentifier(identity)
            }
            return 5
        } catch ConstraintError.duplicateKeys {}
        do {
            _ = try OnDiskCodeRequirement.allOf { Unknown() }
            return 6
        } catch {}
        return 0
    } catch { return 7 }
}
