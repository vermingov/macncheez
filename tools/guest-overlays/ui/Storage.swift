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

@propertyWrapper
public struct AppStorage<Value>: DynamicProperty {
    private let read: () -> Value
    private let write: (Value) -> Void

    public var wrappedValue: Value {
        get { read() }
        nonmutating set { write(newValue) }
    }
    public var projectedValue: Binding<Value> { Binding(get: read, set: write) }

    private init(_ initial: Value, _ key: String, _ store: NSUserDefaults?,
                 get: @escaping (NSUserDefaults, NSString) -> Value?,
                 set: @escaping (NSUserDefaults, NSString, Value) -> Void) {
        let defaults = store ?? defaultPreferences()
        let name = preferenceString(key)
        read = {
            guard defaults.object(forKey: name) != nil else { return initial }
            return get(defaults, name) ?? initial
        }
        write = { set(defaults, name, $0) }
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
