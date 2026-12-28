/// The way back that needs no sight: forgets what was remembered, and brings the displays up to a light that can be
/// read.
@MainActor
package enum Reset {
  package static let runningKey = "running"
  /// At least this share of the range of a display is left after it.
  package static let least = 0.5

  package static func run(
    controls: Controls, light: any OwnLight, displays: any Displays, storage: any PreferencesStorage
  ) async {
    storage.set(nil, forKey: Lights.storageKey)
    storage.set(nil, forKey: runningKey)
    for display in displays.all {
      if let level = light.level(of: display.id) {
        if level < least { _ = light.set(least, on: display.id) }
        continue
      }
      controls.ask(display.id)
    }
    await controls.settle()
    for display in displays.all {
      for feature in [Feature.brightness, .contrast] {
        controls.lift(feature, of: display.id, to: least)
      }
    }
    await controls.settle()
  }
}
