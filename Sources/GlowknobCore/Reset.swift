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

  /// The displays that did not end up bright enough, read again after they were told. Nothing in it means that every
  /// display that could be seen is up.
  package static func run(
    controls: Controls, light: any OwnLight, displays: any Displays, storage: any PreferencesStorage
  ) async -> [Display] {
    storage.set(nil, forKey: Lights.storageKey)
    storage.set(nil, forKey: runningKey)
    var failed: [Display] = []
    for display in displays.all {
      if let level = light.level(of: display.id) {
        if level < least { _ = light.set(least, on: display.id) }
        continue
      }
      controls.ask(display.id)
    }
    await controls.settle()
    let features = [Feature.brightness, .contrast]
    var known: [UInt32: [Feature]] = [:]
    for display in displays.all {
      if controls.isSilent(display.id) { failed.append(display) }
      for feature in features { controls.lift(feature, of: display.id, to: least) }
      known[display.id] = features.filter { controls.reading($0, of: display.id) != nil }
    }
    await controls.settle()
    for display in displays.all where !failed.contains(where: { $0.id == display.id }) {
      if let level = light.level(of: display.id) {
        if level < least - 0.001 { failed.append(display) }
        continue
      }
      guard !(known[display.id] ?? []).isEmpty else { continue }
      await controls.reread(display.id)
      let isUp = (known[display.id] ?? []).allSatisfy {
        (controls.reading($0, of: display.id)?.share ?? 0) >= least - 0.01
      }
      if !isUp { failed.append(display) }
    }
    return failed
  }
}
