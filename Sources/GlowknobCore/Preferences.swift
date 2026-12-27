import Foundation

/// What a key can do.
package enum KeyAction: String, Sendable, CaseIterable {
  case brighter
  case darker
  case louder
  case quieter

  package var name: String {
    switch self {
    case .brighter: "Brighter"
    case .darker: "Darker"
    case .louder: "Louder"
    case .quieter: "Quieter"
    }
  }

  /// The steps of the keys of macOS.
  package static let step = 1.0 / 16

  package var change: Double {
    switch self {
    case .brighter, .louder: Self.step
    case .darker, .quieter: -Self.step
    }
  }
}

package struct Preferences: Sendable, Equatable {
  package var shortcuts: [KeyAction: Shortcut] = [:]
  /// Whether the brightness and volume keys of the keyboard are listened to.
  package var usesKeyboardKeys = false

  package init() {}
}

/// Keeps each preference under its own key, so that one that cannot be read does not take the others with it.
@MainActor
package final class PreferencesStore {
  private static let keyboardKeys = "usesKeyboardKeys"

  private let defaults: any PreferencesStorage
  package private(set) var current: Preferences

  package init(defaults: any PreferencesStorage) {
    self.defaults = defaults
    current = Self.read(defaults)
  }

  private static func name(_ action: KeyAction) -> String { "shortcut.\(action.rawValue)" }

  package func update(_ change: (inout Preferences) -> Void) {
    var next = current
    change(&next)
    guard next != current else { return }
    current = next
    for action in KeyAction.allCases {
      defaults.set(
        next.shortcuts[action].flatMap { try? JSONEncoder().encode($0) }, forKey: Self.name(action))
    }
    defaults.set(next.usesKeyboardKeys, forKey: Self.keyboardKeys)
  }

  private static func read(_ defaults: any PreferencesStorage) -> Preferences {
    var result = Preferences()
    for action in KeyAction.allCases {
      guard let data = defaults.object(forKey: name(action)) as? Data,
        let shortcut = try? JSONDecoder().decode(Shortcut.self, from: data), shortcut.isUsable
      else { continue }
      result.shortcuts[action] = shortcut
    }
    result.usesKeyboardKeys = defaults.object(forKey: keyboardKeys) as? Bool ?? false
    return result
  }
}
