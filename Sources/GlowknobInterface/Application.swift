package import AppKit
package import GlowknobCore

/// What the application needs from the system around it.
@MainActor
package struct Host {
  package let displays: any Displays
  package let trials: any Trials
  package let surface: any Surface
  package let wires: any Wires
  package let light: any OwnLight
  package let defaults: any PreferencesStorage
  package let later: any Later
  /// Puts a window in the middle of a display, with the keyboard.
  package let present: (NSWindow, UInt32) -> Void

  package init(
    displays: any Displays, trials: any Trials, surface: any Surface, wires: any Wires,
    light: any OwnLight,
    defaults: any PreferencesStorage, later: any Later = TaskLater(),
    present: @escaping (NSWindow, UInt32) -> Void
  ) {
    self.displays = displays
    self.trials = trials
    self.surface = surface
    self.wires = wires
    self.light = light
    self.defaults = defaults
    self.later = later
    self.present = present
  }
}

/// Connects the parts.
@MainActor
package final class Application {
  package let menu: MainMenu
  package let switcher: Switcher
  package let lights: Lights
  package let controls: Controls
  package private(set) var question: Question?
  private let host: Host

  package init(_ host: Host) {
    self.host = host
    switcher = Switcher(trials: host.trials)
    controls = Controls(wires: host.wires, light: host.light)
    lights = Lights(
      shade: Shade(surface: host.surface), controls: controls, displays: host.displays,
      storage: host.defaults,
      later: host.later)
    menu = MainMenu(displays: host.displays, switcher: switcher, lights: lights, controls: controls)
    switcher.changed = { [weak self] in self?.follow() }
    host.displays.changed = { [weak self] in
      self?.placeQuestion()
      self?.lights.settle()
    }
  }

  package func start() { lights.settle() }

  package func end() { lights.end() }

  private func follow() {
    guard case .asking(let wish) = switcher.state else {
      question?.close()
      question = nil
      return
    }
    question = Question(wish) { [weak self] in self?.switcher.answer($0) }
    placeQuestion()
  }

  /// macOS moves windows when a display changes, also a moment after the change.
  private func placeQuestion() {
    if let question { host.present(question.window, question.display) }
  }
}
