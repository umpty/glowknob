import Foundation
package import GlowknobCore
package import Observation

@MainActor
package protocol LoginItem: AnyObject {
  var isEnabled: Bool { get }
  /// It is registered, and the user has to allow it in System Settings.
  var needsApproval: Bool { get }
  func setEnabled(_ enabled: Bool) throws
}

@MainActor
@Observable
package final class SettingsModel {
  package private(set) var preferences: Preferences
  package private(set) var refusals: [KeyAction: String] = [:]
  package private(set) var opensAtLogin: Bool
  package private(set) var loginProblem: String?
  package let keys: GlobalKeys
  @ObservationIgnored let character: (UInt16) -> String?
  @ObservationIgnored private let store: PreferencesStore
  @ObservationIgnored private let login: any LoginItem

  package init(
    store: PreferencesStore, keys: GlobalKeys, login: any LoginItem,
    character: @escaping (UInt16) -> String?
  ) {
    self.store = store
    self.keys = keys
    self.login = login
    self.character = character
    preferences = store.current
    opensAtLogin = login.isEnabled
  }

  /// Reads again what can change elsewhere.
  package func refresh() {
    preferences = store.current
    opensAtLogin = login.isEnabled
    loginProblem = nil
    refusals = [:]
    keys.followKeyboard()
  }

  package func setShortcut(_ shortcut: Shortcut?, for action: KeyAction) {
    refusals[action] = nil
    if let problem = keys.set(shortcut, for: action), let shortcut {
      refuse(shortcut, for: action, because: problem)
    }
    preferences = store.current
  }

  package func refuse(_ shortcut: Shortcut, for action: KeyAction, because problem: ShortcutProblem)
  {
    let label = problem.label
    refusals[action] = "\(shortcut.label) \(label.prefix(1).lowercased() + label.dropFirst())"
  }

  /// Why the shortcut does not work, or why the one just typed was not taken.
  package func problem(of action: KeyAction) -> String? {
    refusals[action] ?? keys.problems[action]?.label
  }

  package func setUsesKeyboardKeys(_ isOn: Bool) {
    store.update { $0.usesKeyboardKeys = isOn }
    preferences = store.current
    keys.followKeyboard(asks: true)
  }

  package var keyboardProblem: String? {
    preferences.usesKeyboardKeys && !keys.hearsKeyboard
      ? "Allow it in System Settings, Input Monitoring" : nil
  }

  /// The switch shows what macOS says after it, whatever the call answered.
  package func setOpensAtLogin(_ isOn: Bool) {
    try? login.setEnabled(isOn)
    opensAtLogin = login.isEnabled
    loginProblem =
      if opensAtLogin == isOn { nil } else if login.needsApproval {
        "Allow it in System Settings, Login Items"
      } else { "Refused by macOS" }
  }
}
