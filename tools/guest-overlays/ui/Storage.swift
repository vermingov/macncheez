// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import SwiftUI
import GuestPreferences

extension AttributeScopes {
    public struct SwiftUIAttributes {
        public let foregroundColor: ForegroundColorAttribute

        @frozen public enum ForegroundColorAttribute: AttributedStringKey {
            public typealias Value = Color
            public static var name: String {
                OpenSwiftUIAttributes.ForegroundColorAttribute.name
            }
        }
    }
}

private enum PreferenceStoreKey: EnvironmentKey {
    static var defaultValue: NSUserDefaults { defaultPreferences() }
}

extension EnvironmentValues {
    fileprivate var preferenceStore: NSUserDefaults {
        get { self[PreferenceStoreKey.self] }
        set { self[PreferenceStoreKey.self] = newValue }
    }
}

extension View {
    public func defaultAppStorage(_ store: NSUserDefaults) -> some View {
        environment(\.preferenceStore, store)
    }
}

extension Scene {
    public func defaultAppStorage(_ store: NSUserDefaults) -> some Scene {
        environment(key: PreferenceStoreKey.self, value: store)
    }
}

@propertyWrapper
public struct AppStorage<Value>: DynamicProperty {
    @Environment(\.preferenceStore) private var inherited
    private let explicit: NSUserDefaults?
    private let read: (NSUserDefaults) -> Value
    private let write: (NSUserDefaults, Value) -> Void

    private var defaults: NSUserDefaults { explicit ?? inherited }
    public var wrappedValue: Value {
        get { read(defaults) }
        nonmutating set { write(defaults, newValue) }
    }
    public var projectedValue: Binding<Value> {
        let target = defaults
        return Binding(get: { read(target) }, set: { write(target, $0) })
    }

    private init(_ initial: Value, _ key: String, _ store: NSUserDefaults?,
                 get: @escaping (NSUserDefaults, NSString) -> Value?,
                 set: @escaping (NSUserDefaults, NSString, Value) -> Void) {
        explicit = store
        let name = preferenceString(key)
        read = { defaults in
            guard defaults.object(forKey: name) != nil else { return initial }
            return get(defaults, name) ?? initial
        }
        write = { set($0, name, $1) }
    }

    public init(wrappedValue: Bool, _ key: String, store: NSUserDefaults? = nil) where Value == Bool {
        self.init(wrappedValue, key, store,
                  get: { $0.bool(forKey: $1) != 0 },
                  set: { $0.setBool($2 ? 1 : 0, forKey: $1) })
    }

    public init(wrappedValue: Double, _ key: String, store: NSUserDefaults? = nil) where Value == Double {
        self.init(wrappedValue, key, store,
                  get: { $0.double(forKey: $1) },
                  set: { $0.setDouble($2, forKey: $1) })
    }

    public init(wrappedValue: Value, _ key: String, store: NSUserDefaults? = nil)
    where Value: RawRepresentable, Value.RawValue == String {
        self.init(wrappedValue, key, store, get: { defaults, name in
            guard let text = defaults.string(forKey: name) else { return nil }
            return withExtendedLifetime(text) { Value(rawValue: String(cString: preferenceUTF8(text))) }
        }, set: { $0.setObject(preferenceString($2.rawValue), forKey: $1) })
    }
}

import Observation

extension Bindable where Value: AnyObject, Value: Observable {
    public init(wrappedValue: Value) {
        self.init(baseValue: wrappedValue)
    }
}
