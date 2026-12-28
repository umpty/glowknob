/// The way back that needs no sight: forgets what was remembered, and brings the displays up to a light that can be
/// read.
@MainActor
package enum Reset {
  package static let runningKey = "running"

  /// Who is running now: this start of the Mac, and this process.
  package static func marker(boot: Int, process: Int32) -> String { "\(boot).\(process)" }

  /// Whether the copy that left this mark is gone without having ended, as after a kill or a power cut. Another copy
  /// that still runs, as when a new version takes over, is no such end.
  package static func wasCut(
    _ mark: Any?, boot: Int, process: Int32, isRunning: (Int32) -> Bool
  ) -> Bool {
    guard let mark = mark as? String else { return false }
    let parts = mark.split(separator: ".")
    guard parts.count == 2, Int(parts[0]) == boot, let other = Int32(parts[1]), other != process
    else { return true }
    return !isRunning(other)
  }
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
