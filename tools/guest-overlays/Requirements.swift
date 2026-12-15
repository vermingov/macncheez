// SPDX-License-Identifier: GPL-3.0-or-later
import GuestSigning
import Foundation

public protocol OnDiskConstraint: Codable, Sendable {}

public protocol LaunchConstraint: Codable, Sendable {}

public struct CodeDirectoryHash: OnDiskConstraint, LaunchConstraint {
    fileprivate let digest: [UInt8]

    public init(_ value: Data) {
        digest = value.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in Array(bytes) }
    }
}

public struct ValidationCategory: OnDiskConstraint, LaunchConstraint {
    public struct Value: RawRepresentable, Codable, Hashable, Sendable {
        public let rawValue: Int64
        public init?(rawValue: Int64) {
            guard rawValue == 3 || rawValue == 6 else { return nil }
            self.rawValue = rawValue
        }
        public static var development: Value { Value(rawValue: 3)! }
        public static var developerID: Value { Value(rawValue: 6)! }
    }

    fileprivate let choices: [Value]
    public static func `in`(_ categories: [Value]) -> Self { Self(choices: categories) }
}

public struct SigningIdentifier: OnDiskConstraint, LaunchConstraint {
    fileprivate let identifier: String
    public init(_ identifier: String) { self.identifier = identifier }
}

public struct TeamIdentifier: OnDiskConstraint, LaunchConstraint {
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
    fileprivate var digest: [UInt8]?
    fileprivate var categories: UInt32?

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
            case let value as CodeDirectoryHash:
                guard result.digest == nil else { throw ConstraintError.duplicateKeys }
                result.digest = value.digest
            case let value as ValidationCategory:
                guard result.categories == nil else { throw ConstraintError.duplicateKeys }
                guard !value.choices.isEmpty else { throw UnsupportedRequirement.emptyGroup }
                var mask: UInt32 = 0
                for choice in value.choices {
                    guard choice == .development || choice == .developerID else {
                        throw UnsupportedRequirement.unsupportedConstraint
                    }
                    mask |= 1 << choice.rawValue
                }
                result.categories = mask
            default:
                throw UnsupportedRequirement.unsupportedConstraint
            }
        }
        guard result.signing != nil || result.team != nil || result.digest != nil ||
                result.categories != nil else {
            throw UnsupportedRequirement.emptyGroup
        }
        return result
    }

    fileprivate func evaluate(_ code: SecStaticCode) -> ValidationResult {
        var identifier = signing ?? ""
        var group = team ?? ""
        let status = identifier.withUTF8 { id in
            group.withUTF8 { members in
                (digest ?? []).withUnsafeBufferPointer { hash in
                    validateIdentity(code, id.baseAddress, signing == nil ? -1 : id.count,
                                     members.baseAddress, team == nil ? -1 : members.count,
                                     hash.baseAddress, digest == nil ? -1 : hash.count, categories ?? 0)
                }
            }
        }
        return ValidationResult(signatureIsValid: true, requirementMatched: status == 0,
                                failureReason: status)
    }
}

// Every currently representable constraint is also a LaunchConstraint.
// This value is a conversion only. It never grants permission to run code.
public struct LaunchCodeRequirement {
    internal let requirement: OnDiskCodeRequirement

    public init(_ requirement: OnDiskCodeRequirement) throws {
        self.requirement = requirement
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
