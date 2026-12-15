// SPDX-License-Identifier: GPL-3.0-or-later
import GuestSigning
import Foundation
import LightweightCodeRequirements

private struct Unknown: OnDiskConstraint {}

@_cdecl("checkRequirements")
public func checkRequirements(_ code: SecStaticCode, _ expected: UnsafePointer<CChar>,
                              _ signedBundle: Int32, _ digest: UnsafePointer<UInt8>?) -> Int32 {
    let identity = String(cString: expected)
    do {
        let single = try OnDiskCodeRequirement.allOf { SigningIdentifier(identity) }
        let result = SecStaticCodeCheckValidityWithOnDiskRequirement(
            code: code, flags: [], requirement: single)
        if signedBundle == 0 {
            return !result.signatureIsValid && !result.requirementMatched && result.failureReason != 0 ? 0 : 1
        }
        guard result.signatureIsValid, result.requirementMatched, result.failureReason == 0 else { return 2 }
        guard let digest else { return 13 }
        let hash = CodeDirectoryHash(Data(bytes: digest, count: 20))
        let exact = try OnDiskCodeRequirement.allOf { SigningIdentifier(identity); hash }
        _ = try LaunchCodeRequirement(exact)
        guard SecStaticCodeCheckValidityWithOnDiskRequirement(
            code: code, flags: [], requirement: exact).requirementMatched else { return 14 }
        var changed = Array(UnsafeBufferPointer(start: digest, count: 20))
        changed[19] ^= 1
        for size in [0, 8, 19, 20] {
            let other = changed.withUnsafeBytes { CodeDirectoryHash(Data(bytes: $0.baseAddress!, count: size)) }
            let wrong = try OnDiskCodeRequirement.allOf { other }
            let rejected = SecStaticCodeCheckValidityWithOnDiskRequirement(
                code: code, flags: [], requirement: wrong)
            guard rejected.signatureIsValid, !rejected.requirementMatched else { return 15 }
        }
        do {
            _ = try OnDiskCodeRequirement.allOf { hash; hash }
            return 16
        } catch ConstraintError.duplicateKeys {}
        guard ValidationCategory.Value.developerID.rawValue == 6,
              ValidationCategory.Value.development.rawValue == 3,
              ValidationCategory.Value(rawValue: -1) == nil else { return 17 }
        let developer = try OnDiskCodeRequirement.allOf {
            SigningIdentifier(identity)
            ValidationCategory.in([.developerID])
            hash
        }
        let development = try OnDiskCodeRequirement.allOf { ValidationCategory.in([.development]) }
        let either = try OnDiskCodeRequirement.allOf { ValidationCategory.in([.development, .developerID]) }
        for item in [developer, either] {
            _ = try LaunchCodeRequirement(item)
            guard SecStaticCodeCheckValidityWithOnDiskRequirement(
                code: code, flags: [], requirement: item).requirementMatched else { return 18 }
        }
        guard !SecStaticCodeCheckValidityWithOnDiskRequirement(
            code: code, flags: [], requirement: development).requirementMatched else { return 19 }
        do {
            _ = try OnDiskCodeRequirement.allOf { ValidationCategory.in([]) }
            return 20
        } catch {}
        do {
            _ = try OnDiskCodeRequirement.allOf {
                ValidationCategory.in([.developerID])
                ValidationCategory.in([.development])
            }
            return 21
        } catch ConstraintError.duplicateKeys {}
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
