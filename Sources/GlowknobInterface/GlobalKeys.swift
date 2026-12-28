package import GlowknobCore
package import Observation

@MainActor
package protocol HotKeys: AnyObject {
  /// Called when a combination may have become free, or a key has moved to another place on the keyboard.
  var changed: () -> Void { get set }
  /// Calls `action` when the keys are pressed in any program, until the registration is released.
  /// Fails when the system or another program does not let go of the keys.
  func register(_ shortcut: Shortcut, action: @escaping @MainActor () -> Void)
    -> Result<HotKeyRegistration, ShortcutProblem>
  /// Calls `heard` for the next key that is pressed with `modifiers`, also when another program or the system would get
  /// it. Says why when the combination cannot be had.
  func listen(
    with modifiers: Shortcut.Modifiers,
    heard: @escaping @MainActor (UInt16, ShortcutProblem?) -> Void
  ) -> HotKeyRegistration
}

/// A hot key that works until it is released.
@MainActor
package final class HotKeyRegistration {
  private var free: (@MainActor () -> Void)?

  package init(release: @escaping @MainActor () -> Void) { free = release }

  package func release() {
    free?()
    free = nil
  }
}

/// The brightness and volume keys of the keyboard, which macOS shows only to who may listen.
@MainActor
package protocol KeyboardKeys: AnyObject {
  /// Whether macOS lets this program listen now.
  var isAllowed: Bool { get }
  /// Makes macOS ask the user, once.
  func ask()
  /// Listens until it gets nothing. Says whether macOS lets it.
  func listen(_ heard: (@MainActor (KeyAction) -> Void)?) -> Bool
}

/// The shortcuts that work in every program, and why one does not when it does not.
@MainActor
@Observable
package final class GlobalKeys {
  package private(set) var problems: [KeyAction: ShortcutProblem] = [:]
  package private(set) var hearsKeyboard = false
  @ObservationIgnored package var pressed: (KeyAction, _ isMacKey: Bool) -> Void = { _, _ in }
  @ObservationIgnored private var registrations: [HotKeyRegistration] = []
  @ObservationIgnored private var isPaused = false
  @ObservationIgnored private let hotKeys: any HotKeys
  @ObservationIgnored private let keyboard: any KeyboardKeys
  @ObservationIgnored private let store: PreferencesStore

  package init(hotKeys: any HotKeys, keyboard: any KeyboardKeys, store: PreferencesStore) {
    self.hotKeys = hotKeys
    self.keyboard = keyboard
    self.store = store
    hotKeys.changed = { [weak self] in self?.register() }
  }

  /// Gives the keys back to the system while the user types a new combination.
  package func pause() {
    isPaused = true
    release()
  }

  package func resume() {
    isPaused = false
    register()
  }

  /// Hears the next key that is pressed with `modifiers`, whoever would get it.
  package func listen(
    with modifiers: Shortcut.Modifiers,
    heard: @escaping @MainActor (UInt16, ShortcutProblem?) -> Void
  ) -> HotKeyRegistration { hotKeys.listen(with: modifiers, heard: heard) }

  /// Uses `shortcut` from now on, or leaves everything as it was and says why.
  package func set(_ shortcut: Shortcut?, for action: KeyAction) -> ShortcutProblem? {
    if let shortcut, shortcut != store.current.shortcuts[action] {
      if store.current.shortcuts.contains(where: { $0.value == shortcut }) { return .usedHere }
      release()
      defer { register() }
      switch hotKeys.register(shortcut, action: {}) {
      case .success(let trial): trial.release()
      case .failure(let problem): return problem
      }
    }
    store.update { $0.shortcuts[action] = shortcut }
    register()
    return nil
  }

  package func register() {
    release()
    guard !isPaused else { return }
    var problems: [KeyAction: ShortcutProblem] = [:]
    for action in KeyAction.allCases {
      guard let shortcut = store.current.shortcuts[action] else { continue }
      switch hotKeys.register(shortcut, action: { [weak self] in self?.pressed(action, false) }) {
      case .success(let registration): registrations.append(registration)
      case .failure(let problem): problems[action] = problem
      }
    }
    if problems != self.problems { self.problems = problems }
  }

  /// Also called again when a settings window opens, because the user may have allowed it since.
  package func followKeyboard(asks: Bool = false) {
    let isWanted = store.current.usesKeyboardKeys
    if isWanted, asks, !keyboard.isAllowed { keyboard.ask() }
    let heard: @MainActor (KeyAction) -> Void = { [weak self] in self?.pressed($0, true) }
    let hears = keyboard.listen(isWanted ? heard : nil)
    if hearsKeyboard != (isWanted && hears) { hearsKeyboard = isWanted && hears }
  }

  private func release() {
    for registration in registrations { registration.release() }
    registrations = []
  }
}

extension ShortcutProblem {
  package var label: String {
    switch self {
    case .usedByApplication: "Used by another application"
    case .usedBySystem: "Used by macOS"
    case .usedHere: "Used by another line"
    case .refused: "Not possible"
    }
  }
}
