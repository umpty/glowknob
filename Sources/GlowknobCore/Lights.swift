package import Foundation

/// Where preferences are kept. For the application these are the defaults of the user.
@MainActor
package protocol PreferencesStorage: AnyObject {
  func object(forKey key: String) -> Any?
  func set(_ value: Any?, forKey key: String)
}

extension UserDefaults: PreferencesStorage {}

/// Runs something a little later.
@MainActor
package protocol Later: AnyObject {
  func after(_ delay: Duration, _ action: @escaping @MainActor () -> Void)
}

package final class TaskLater: Later {
  package init() {}
  package func after(_ delay: Duration, _ action: @escaping @MainActor () -> Void) {
    Task {
      try? await Task.sleep(for: delay)
      action()
    }
  }
}

/// The brightness of every display, from 0 to 1. What is remembered is the share of the light that is let through.
@MainActor
package final class Lights {
  package static let storageKey = "light"
  /// A display is told a new value at most this often. Bursts of changes are known to hang the display of a Mac.
  package static let interval = Duration.milliseconds(50)

  /// The part of the slider below the lowest light of the display itself.
  package static let dark = 0.25

  private let shade: Shade
  private let controls: Controls
  private let displays: any Displays
  private let storage: any PreferencesStorage
  private let later: any Later
  private var shares: [String: Double]
  private static let settleAgain = [Duration.seconds(1), .seconds(3), .seconds(8)]
  private var settling = 0
  private var isSuspended = false
  private var isWaiting = false
  private var changed: Set<String> = []
  private var lights: [UInt32: Double] = [:]

  package init(
    shade: Shade, controls: Controls, displays: any Displays, storage: any PreferencesStorage,
    later: any Later
  ) {
    self.shade = shade
    self.controls = controls
    self.displays = displays
    self.storage = storage
    self.later = later
    let stored = storage.object(forKey: Self.storageKey) as? [String: Any] ?? [:]
    shares = stored.compactMapValues { $0 as? Double }.filter { Shade.darkest...1 ~= $0.value }
  }

  package func level(of display: Display) -> Double {
    let shade = ((shares[display.key] ?? 1) - Shade.darkest) / (1 - Shade.darkest)
    guard let light = controls.share(.brightness, of: display.id) else { return shade }
    return shade < 1 ? Self.dark * shade : Self.dark + (1 - Self.dark) * light
  }

  /// Goes on from where the slider is, and returns where it is then.
  package func change(by change: Double, on display: Display) -> Double {
    let level = level(of: display)
    var next = level + change
    if change < 0 ? level > Self.dark : level >= Self.dark,
      let light = controls.share(
        .brightness, of: display.id, changedBy: change / (1 - Self.dark))
    {
      next = Self.dark + (1 - Self.dark) * light
    }
    set(next, on: display)
    return min(1, max(0, next))
  }

  package func set(_ level: Double, on display: Display) {
    guard level.isFinite else { return }
    let level = min(1, max(0, level))
    var shade = level
    if controls.share(.brightness, of: display.id) != nil {
      shade = min(1, level / Self.dark)
      lights[display.id] = max(0, (level - Self.dark) / (1 - Self.dark))
    }
    shares[display.key] = Shade.darkest + (1 - Shade.darkest) * shade
    changed.insert(display.key)
    if !isWaiting { flush() }
  }

  /// Sets everything again, after a display came, went, changed or woke up. macOS puts the profile of a display back a
  /// moment later, so it is done again.
  package func settle() {
    guard !isSuspended else { return }
    controls.forgetAll()
    settleOnce()
    settling += 1
    for delay in Self.settleAgain {
      later.after(delay) { [weak self, settling] in
        if let self, settling == self.settling { settleOnce() }
      }
    }
  }

  /// Somebody else uses the displays again, and the darkness comes back.
  package func resume() {
    isSuspended = false
    settle()
  }

  private func settleOnce() {
    guard !isSuspended else { return }
    let all = displays.all
    shade.forget(allBut: Set(all.map(\.id)))
    controls.forget(allBut: Set(all.map(\.id)))
    for display in all { apply(display) }
  }

  /// Gives the displays back, and keeps them until `resume`.
  package func end() {
    isSuspended = true
    shade.clearAll()
  }

  private func flush() {
    guard !changed.isEmpty else {
      isWaiting = false
      return
    }
    if !isSuspended {
      for display in displays.all where changed.contains(display.key) { apply(display) }
    }
    for (display, light) in lights { controls.set(.brightness, to: light, on: display) }
    changed = []
    lights = [:]
    storage.set(shares, forKey: Self.storageKey)
    isWaiting = true
    later.after(Self.interval) { [weak self] in self?.flush() }
  }

  private func apply(_ display: Display) {
    shade.set(shares[display.key] ?? 1, on: display.id)
  }
}
