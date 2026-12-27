package import AppKit
package import GlowknobCore

/// What the application needs from the system around it.
@MainActor
package struct Host {
  package let displays: any Displays
  package let trials: any Trials
  /// Puts a window in the middle of a display, with the keyboard.
  package let present: (NSWindow, UInt32) -> Void

  package init(
    displays: any Displays, trials: any Trials, present: @escaping (NSWindow, UInt32) -> Void
  ) {
    self.displays = displays
    self.trials = trials
    self.present = present
  }
}

/// Connects the parts.
@MainActor
package final class Application {
  package let menu: MainMenu
  package let switcher: Switcher
  package private(set) var question: Question?
  private let host: Host

  package init(_ host: Host) {
    self.host = host
    switcher = Switcher(trials: host.trials)
    menu = MainMenu(displays: host.displays, switcher: switcher)
    switcher.changed = { [weak self] in self?.follow() }
    host.displays.changed = { [weak self] in self?.placeQuestion() }
  }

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
