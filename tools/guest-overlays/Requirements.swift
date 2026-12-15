// SPDX-License-Identifier: GPL-3.0-or-later
import GuestSigning

public protocol OnDiskConstraint: Codable, Sendable {}

public struct SigningIdentifier: OnDiskConstraint {
    fileprivate let identifier: String
    public init(_ identifier: String) { self.identifier = identifier }
}

public struct TeamIdentifier: OnDiskConstraint {
    fileprivate let identifier: String
    public init(_ identifier: String) { self.identifier = identifier }
}

@resultBuilder
public struct OnDiskConstraintBuilder {
    public static func buildExpression(_ constraint: any OnDiskConstraint) -> [any OnDiskConstraint] {
        [constraint]
    }

    public static func buildBlock(_ components: [any OnDiskConstraint]...) -> [any OnDiskConstraint] {
        components.flatMap { $0 }
    }
}

public enum ConstraintError: Error {
    case duplicateKeys
}

private enum UnsupportedRequirement: Error {
    case unsupportedConstraint, emptyGroup
}

public struct OnDiskCodeRequirement {
    fileprivate var signing: String?
    fileprivate var team: String?

    public static func allOf(@OnDiskConstraintBuilder requirement: () -> [any OnDiskConstraint])
        throws -> OnDiskCodeRequirement {
        var result = OnDiskCodeRequirement()
        for item in requirement() {
            switch item {
            case let value as SigningIdentifier:
                guard result.signing == nil else { throw ConstraintError.duplicateKeys }
                result.signing = value.identifier
            case let value as TeamIdentifier:
                guard result.team == nil else { throw ConstraintError.duplicateKeys }
                result.team = value.identifier
            default:
                throw UnsupportedRequirement.unsupportedConstraint
            }
        }
        guard result.signing != nil || result.team != nil else {
            throw UnsupportedRequirement.emptyGroup
        }
        return result
    }

    fileprivate func evaluate(_ code: SecStaticCode) -> ValidationResult {
        var identifier = signing ?? ""
        var group = team ?? ""
        let status = identifier.withUTF8 { id in
            group.withUTF8 { members in
                validateIdentity(code, id.baseAddress, signing == nil ? -1 : id.count,
                                 members.baseAddress, team == nil ? -1 : members.count)
            }
        }
        return ValidationResult(signatureIsValid: true, requirementMatched: status == 0,
                                failureReason: status)
    }
}

public struct ValidationResult {
    public let signatureIsValid: Bool
    public let requirementMatched: Bool
    public let failureReason: Int32

    fileprivate static func failure(_ status: Int32) -> Self {
        Self(signatureIsValid: false, requirementMatched: false, failureReason: status)
    }
}

public func SecStaticCodeCheckValidityWithOnDiskRequirement(
    code: SecStaticCode, flags: SecCSFlags, requirement: OnDiskCodeRequirement
) -> ValidationResult {
    let status = SecStaticCodeCheckValidity(code, flags.rawValue, nil)
    guard status == 0 else { return .failure(status) }
    return requirement.evaluate(code)
}

public func SecCodeCheckValidityWithOnDiskRequirement(
    code: SecCode, flags: SecCSFlags, requirement: OnDiskCodeRequirement
) -> ValidationResult {
    let status = SecCodeCheckValidity(code, flags.rawValue, nil)
    guard status == 0 else { return .failure(status) }
    var copyStatus: Int32 = 0
    let snapshot = withUnsafeMutablePointer(to: &copyStatus) { copyStaticIdentity(code, $0) }
    guard let disk = snapshot, copyStatus == 0 else {
        return .failure(copyStatus == 0 ? -2070 : copyStatus)
    }
    return SecStaticCodeCheckValidityWithOnDiskRequirement(code: disk, flags: [],
                                                           requirement: requirement)
}
