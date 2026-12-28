package import AppKit
package import GlowknobCore

/// Where the person is and what they hear.
@MainActor
package protocol Surroundings: AnyObject {
  /// The display with the pointer on it.
  var pointed: UInt32? { get }
  /// The name of the display that the sound goes to, when macOS cannot change how loud it is.
  var soundDisplay: String? { get }
}

/// What the application needs from the system around it.
@MainActor
package struct Host {
  package let displays: any Displays
  package let trials: any Trials
  package let surface: any Surface
  package let wires: any Wires
  package let light: any OwnLight
  package let around: any Surroundings
  package let hotKeys: any HotKeys
  package let keyboard: any KeyboardKeys
  package let login: any LoginItem
  package let defaults: any PreferencesStorage
  package let character: (UInt16) -> String?
  package var later: any Later = TaskLater()
  /// Somebody holds a key at the start, to begin without what was remembered.
  package var safeStart = false
  /// The start of the Mac, this process, and whether another one runs: to tell an end that was meant from one that was not.
  package var boot = 0
  package var process: Int32 = 1
  package var isRunning: (Int32) -> Bool = { _ in false }
  /// Puts a window in the middle of a display, or of the one in use, with the keyboard.
  package var present: (NSWindow, UInt32?) -> Void = { $0.present(on: $1) }
  package var indicate: (Indicator) -> Void = { $0.show() }

  package init(
    displays: any Displays, trials: any Trials, surface: any Surface, wires: any Wires,
    light: any OwnLight, around: any Surroundings, hotKeys: any HotKeys,
    keyboard: any KeyboardKeys, login: any LoginItem, defaults: any PreferencesStorage,
    character: @escaping (UInt16) -> String?, safeStart: Bool = false
  ) {
    self.safeStart = safeStart
    self.displays = displays
    self.trials = trials
    self.surface = surface
    self.wires = wires
    self.light = light
    self.around = around
    self.hotKeys = hotKeys
    self.keyboard = keyboard
    self.login = login
    self.defaults = defaults
    self.character = character
  }
}
