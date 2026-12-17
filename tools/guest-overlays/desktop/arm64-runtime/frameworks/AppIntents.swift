// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

// Public Swift model and in-process intent execution. No registration with
// a system assistant, account services or a global shortcut handler.
public protocol PersistentlyIdentifiable {
    static var persistentIdentifier: String { get }
}
extension PersistentlyIdentifiable {
    public static var persistentIdentifier: String { String(reflecting: Self.self) }
}
public protocol AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { get }
}
extension AppIntentsPackage {
    public static var includedPackages: [any AppIntentsPackage.Type] { [] }
}
public struct IntentDescription: ExpressibleByStringLiteral {
    public let text: String
    public init(stringLiteral value: String) { text = value }
}
public struct TypeDisplayRepresentation: ExpressibleByStringLiteral {
    public let name: String
    public init(stringLiteral value: String) { name = value }
}
public struct DisplayRepresentation: ExpressibleByStringLiteral {
    public struct Image {
        public let systemName: String
        public init(systemName: String) { self.systemName = systemName }
    }
    public let image: Image?
    public init(stringLiteral value: String) { self.init(title: LocalizedStringResource(stringLiteral: value)) }
    public let title: LocalizedStringResource
    public let subtitle: LocalizedStringResource?
    public init(title: LocalizedStringResource, subtitle: LocalizedStringResource? = nil, image: Image? = nil) {
        self.image = image
        self.title = title
        self.subtitle = subtitle
    }
}
public protocol TypeDisplayRepresentable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { get }
}
public protocol InstanceDisplayRepresentable: CustomLocalizedStringResourceConvertible {
    var displayRepresentation: DisplayRepresentation { get }
}
public protocol DisplayRepresentable: TypeDisplayRepresentable, InstanceDisplayRepresentable {}
public protocol CaseDisplayRepresentable: CaseIterable, Hashable, CustomLocalizedStringResourceConvertible {
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] { get }
}
extension InstanceDisplayRepresentable {
    public var localizedStringResource: LocalizedStringResource { displayRepresentation.title }
}
extension CaseDisplayRepresentable {
    public var localizedStringResource: LocalizedStringResource {
        Self.caseDisplayRepresentations[self]?.title ?? LocalizedStringResource(stringLiteral: String(describing: self))
    }
}
public protocol StaticDisplayRepresentable: CaseDisplayRepresentable, TypeDisplayRepresentable {}

public protocol IntentResult: Sendable {
    associatedtype Value
    var value: Value? { get }
}
public struct IntentResultContainer<Value: Sendable, OpensIntent, ShowsSnippetView, ProvidesDialog>: IntentResult {
    public let value: Value?
}
extension IntentResult {
    public static func result() -> IntentResultContainer<Never, Never, Never, Never>
        where Self == IntentResultContainer<Never, Never, Never, Never> { Self(value: nil) }
}
public protocol ParameterSummary {}
private struct DefaultSummary: ParameterSummary {}
public enum IntentAuthenticationPolicy { case alwaysAllowed, requiresAuthentication, requiresLocalDeviceAuthentication }
public enum InputConnectionBehavior { case `default`, connectToPreviousIntentResult, neverConnect }
public struct IntentModes: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let background = IntentModes(rawValue: 1)
    public static let foreground = IntentModes(rawValue: 2)
}
public protocol _SupportsAppDependencies {}
public protocol AppIntent: PersistentlyIdentifiable, _SupportsAppDependencies, Sendable {
    associatedtype PerformResult: IntentResult
    associatedtype SummaryContent: ParameterSummary
    static var title: LocalizedStringResource { get }
    static var description: IntentDescription? { get }
    static var openAppWhenRun: Bool { get }
    static var supportedModes: IntentModes { get }
    static var isDiscoverable: Bool { get }
    static var authenticationPolicy: IntentAuthenticationPolicy { get }
    static var parameterSummary: SummaryContent { get }
    init()
    func perform() async throws -> PerformResult
}
extension AppIntent {
    public static var persistentIdentifier: String { String(reflecting: Self.self) }
    public static var description: IntentDescription? { nil }
    public static var openAppWhenRun: Bool { false }
    public static var supportedModes: IntentModes { openAppWhenRun ? .foreground : .background }
    public static var isDiscoverable: Bool { true }
    public static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }
    public static var parameterSummary: some ParameterSummary { DefaultSummary() }
}
public protocol Resolver: Hashable, Sendable {
    associatedtype Input: _IntentValue
    associatedtype Output: _IntentValue
    func resolve(from input: Input) async throws -> Output?
}
public protocol ResolverSpecification: Hashable, Sendable, Sequence where Element == any Resolver {
    associatedtype Output: _IntentValue
}
public struct EmptyResolverSpecification<Value: _IntentValue>: ResolverSpecification {
    public typealias Output = Value
    public init() {}
    public func makeIterator() -> EmptyCollection<any Resolver>.Iterator {
        EmptyCollection<any Resolver>().makeIterator()
    }
}
public protocol _IntentValue {
    associatedtype ValueType: _IntentValue = Self
    associatedtype UnwrappedType: _IntentValue = Self
    associatedtype Specification: ResolverSpecification
    static var defaultResolverSpecification: Specification { get }
}
extension String: _IntentValue {
    public static var defaultResolverSpecification: EmptyResolverSpecification<String> { .init() }
    public struct IntentInputOptions {
        public let multiline: Bool
        public init(multiline: Bool = false) { self.multiline = multiline }
    }
}
extension Optional: _IntentValue where Wrapped: _IntentValue {
    public typealias ValueType = Wrapped.ValueType
    public typealias UnwrappedType = Wrapped
    public static var defaultResolverSpecification: EmptyResolverSpecification<Wrapped> { .init() }
}
public protocol AppValue: PersistentlyIdentifiable, TypeDisplayRepresentable, _IntentValue, Sendable {}
public protocol AppEnum: AppValue, StaticDisplayRepresentable, RawRepresentable
    where RawValue: LosslessStringConvertible {}
extension AppEnum {
    public static var defaultResolverSpecification: some ResolverSpecification {
        EmptyResolverSpecification<Self>()
    }
}
public protocol EntityIdentifierConvertible {
    var entityIdentifierString: String { get }
    init?(entityIdentifierString: String)
}
extension String: EntityIdentifierConvertible {
    public var entityIdentifierString: String { self }
    public init?(entityIdentifierString: String) { self = entityIdentifierString }
}

public protocol ResultsCollection<Result> {
    associatedtype Result: _IntentValue
    var items: [Result.ValueType] { get }
    var promptLabel: LocalizedStringResource? { get }
}
extension Array: ResultsCollection where Element: _IntentValue {
    public typealias Result = Element
    public var items: [Element.ValueType] { compactMap { $0 as? Element.ValueType } }
    public var promptLabel: LocalizedStringResource? { nil }
}
public protocol DynamicOptionsProvider: _SupportsAppDependencies {
    associatedtype Result: ResultsCollection
    associatedtype DefaultValue: _IntentValue = Result.Result
    func results() async throws -> Result
    func defaultResult() async -> DefaultValue?
}
extension DynamicOptionsProvider {
    public func defaultResult() async -> DefaultValue? { nil }
}
public protocol AppEntity: AppValue, DisplayRepresentable, Identifiable
    where Self == ValueType, ID: EntityIdentifierConvertible, ID: Sendable {
    associatedtype DefaultQuery: EntityQuery where DefaultQuery.Entity == Self
    static var defaultQuery: DefaultQuery { get }
}
extension AppEntity {
    public static var defaultResolverSpecification: EmptyResolverSpecification<Self> { .init() }
}
public protocol EntityQuery: DynamicOptionsProvider, PersistentlyIdentifiable where Result.Result == Entity {
    associatedtype Entity: AppEntity
    init()
    func entities(for identifiers: [Entity.ID]) async throws -> [Entity]
    func suggestedEntities() async throws -> Result
}
extension EntityQuery {
    public func results() async throws -> Result { try await suggestedEntities() }
}
public protocol EntityStringQuery: EntityQuery {
    func entities(matching string: String) async throws -> Result
}

public struct IntentDialog: ExpressibleByStringLiteral {
    public let text: String
    public init(stringLiteral value: String) { text = value }
}
public struct FocusFilterAppContext {
    public let status: String?
    public init(status: String? = nil) { self.status = status }
}
public struct FocusFilterSuggestionContext {
    public let name: String
    public init(name: String) { self.name = name }
}
public protocol SetFocusFilterIntent: AppIntent, InstanceDisplayRepresentable {
    static func suggestedFocusFilters(for context: FocusFilterSuggestionContext) async -> [Self]
    var appContext: FocusFilterAppContext { get }
}
extension SetFocusFilterIntent {
    public static func suggestedFocusFilters(for context: FocusFilterSuggestionContext) async -> [Self] { [] }
    public var appContext: FocusFilterAppContext { FocusFilterAppContext() }
}

@propertyWrapper
public final class IntentParameter<Value: _IntentValue & Sendable> {
    private var stored: Value?
    public private(set) var title, description: LocalizedStringResource?
    public private(set) var requestValueDialog, requestDisambiguationDialog: IntentDialog?
    public private(set) var inputConnectionBehavior: InputConnectionBehavior = .default
    public private(set) var supportedValues: [Value.ValueType]?
    public private(set) var inputOptions: String.IntentInputOptions?
    public var wrappedValue: Value {
        get {
            guard let stored else { preconditionFailure("Intent parameter requires a value before execution") }
            return stored
        }
        set { stored = newValue }
    }
    public init(wrappedValue: Value) { stored = wrappedValue }
    private init(_ title: LocalizedStringResource, _ description: LocalizedStringResource?,
                 _ initial: Value.UnwrappedType?, _ dialog: IntentDialog?, _ behavior: InputConnectionBehavior) {
        self.title = title
        self.description = description
        self.stored = initial as? Value
        requestValueDialog = dialog
        inputConnectionBehavior = behavior
    }
}
extension IntentParameter where Value.ValueType == String {
    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil,
                            default initial: _const Value.UnwrappedType? = nil, inputOptions: String.IntentInputOptions? = nil,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: _const InputConnectionBehavior = .default) {
        self.init(title, description, initial, requestValueDialog, inputConnectionBehavior)
        self.inputOptions = inputOptions
    }
}
extension IntentParameter where Value.ValueType: AppEntity {
    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil,
                            default initial: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil,
                            requestDisambiguationDialog: IntentDialog? = nil,
                            inputConnectionBehavior: _const InputConnectionBehavior = .default) {
        self.init(title, description, initial, requestValueDialog, inputConnectionBehavior)
        self.requestDisambiguationDialog = requestDisambiguationDialog
    }
}
extension IntentParameter where Value.ValueType: AppEnum {
    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil,
                            default initial: _const Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil,
                            requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: _const InputConnectionBehavior = .default,
                            supportedValues: [Value.ValueType]) {
        self.init(title, description, initial, requestValueDialog, inputConnectionBehavior)
        self.requestDisambiguationDialog = requestDisambiguationDialog
        self.supportedValues = supportedValues
    }
}
