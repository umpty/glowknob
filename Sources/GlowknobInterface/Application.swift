import AppKit
package import GlowknobCore

/// Connects the parts.
@MainActor
package final class Application {
  package let menu: MainMenu
  package let switcher: Switcher
  package let lights: Lights
  package let controls: Controls
  package let settings: SettingsModel
  package let arrangements: Arrangements
  package let blackout: Blackout
  package let keys: GlobalKeys
  package private(set) var question: Question?
  private let host: Host
  private lazy var indicator = Indicator()
  private var settingsWindow: NSWindow?

  package init(_ host: Host) {
    self.host = host
    // An end that was not meant may have left a display dark that nobody can see, so the darkness is not taken again.
    let mark = host.defaults.object(forKey: Reset.runningKey)
    if host.safeStart
      || Reset.wasCut(
        mark, boot: host.boot, process: host.process, isRunning: host.isRunning)
    {
      host.defaults.set(nil, forKey: Lights.storageKey)
    }
    host.defaults.set(
      Reset.marker(boot: host.boot, process: host.process), forKey: Reset.runningKey)
    switcher = Switcher(trials: host.trials, later: host.later)
    arrangements = Arrangements(
      displays: host.displays, switcher: switcher, storage: host.defaults, later: host.later)
    controls = Controls(wires: host.wires, light: host.light)
    lights = Lights(
      shade: Shade(surface: host.surface), controls: controls, displays: host.displays,
      storage: host.defaults, later: host.later)
    blackout = Blackout(surface: host.surface, displays: host.displays)
    menu = MainMenu(
      displays: host.displays, switcher: switcher, lights: lights, controls: controls,
      arrangements: arrangements, blackout: blackout)
    let store = PreferencesStore(defaults: host.defaults)
    keys = GlobalKeys(hotKeys: host.hotKeys, keyboard: host.keyboard, store: store)
    settings = SettingsModel(
      store: store, keys: keys, login: host.login, character: host.character)
    switcher.changed = { [weak self] in self?.follow() }
    host.displays.changed = { [weak self] in
      self?.placeQuestion()
      self?.lights.settle()
      self?.arrangements.settle()
      self?.blackout.settle()
    }
    keys.pressed = { [weak self] in self?.act($0, isMacKey: $1) }
    menu.showSettings = { [weak self] in self?.showSettings() }
  }

  package func start() {
    lights.settle()
    keys.register()
    keys.followKeyboard()
  }

  package func end() {
    suspend()
    let mine = Reset.marker(boot: host.boot, process: host.process)
    if host.defaults.object(forKey: Reset.runningKey) as? String == mine {
      host.defaults.set(nil, forKey: Reset.runningKey)
    }
  }

  /// Everything that was made dark or black goes back, for a person who leaves the session while this goes on.
  package func suspend() {
    blackout.endAll()
    lights.end()
  }

  /// Raises what was lowered too far, and gives up after this long: a display that does not answer must not keep the
  /// application from ending.
  package func restoreBeforeEnding(within limit: Duration = .seconds(4)) async {
    await withCheckedContinuation { (waiting: CheckedContinuation<Void, Never>) in
      var isDone = false
      let finish = {
        if !isDone {
          isDone = true
          waiting.resume()
        }
      }
      Task {
        await controls.putBack()
        finish()
      }
      Task {
        try? await Task.sleep(for: limit)
        finish()
      }
    }
  }

  package func resume() { lights.resume() }

  private func follow() {
    menu.stateChanged()
    guard case .asking(let wish) = switcher.state else {
      question?.close()
      question = nil
      return
    }
    question = Question(wish, on: switcher.display) { [weak self] in self?.switcher.answer($0) }
    placeQuestion()
  }

  /// macOS moves windows when a display changes, also a moment after the change.
  private func placeQuestion() {
    if let question { host.present(question.window, question.display) }
  }

  private func showSettings() {
    settings.refresh()
    let window = settingsWindow ?? SettingsWindow.make(settings)
    settingsWindow = window
    host.present(window, nil)
  }

  /// A key of the keyboard is also heard by macOS, so what macOS does with it is left to macOS.
  private func act(_ action: KeyAction, isMacKey: Bool) {
    let all = host.displays.all
    let pointed = all.first { $0.id == host.around.pointed }
    let display: Display?
    switch action {
    case .brighter, .darker:
      display = pointed
      if isMacKey, let display, host.light.level(of: display.id) != nil { return }
    case .louder, .quieter:
      let name = host.around.soundDisplay
      display = all.first { $0.name == name } ?? (isMacKey ? nil : pointed)
    }
    guard let display else { return }
    controls.whenKnown(display.id) { [weak self] in self?.change(action, display) }
  }

  private func change(_ action: KeyAction, _ display: Display) {
    let level: Double
    switch action {
    case .brighter, .darker:
      level = lights.change(by: action.change, on: display)
    case .louder, .quieter:
      guard
        let share = controls.share(.volume, of: display.id, changedBy: action.change)
      else { return }
      level = share
      controls.set(.volume, to: level, on: display.id)
    }
    let screen = NSScreen.screens.first { $0.number == display.id }
    indicator.prepare(action, level: level, in: screen?.visibleFrame ?? .zero)
    host.indicate(indicator)
  }
}
