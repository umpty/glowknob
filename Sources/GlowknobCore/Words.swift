import Foundation

package enum Words {
  package static func size(_ size: Size) -> String { "\(size.width) × \(size.height)" }

  /// `60 Hz`, `59.94 Hz`.
  package static func rate(_ rate: Double) -> String {
    let number = rate.formatted(
      .number.precision(.fractionLength(0...2)).grouping(.never).locale(
        Locale(identifier: "en_US_POSIX")))
    return "\(number) Hz"
  }

  package static func problem(_ problem: Switcher.Problem) -> String {
    switch problem {
    case .refused: "Refused by macOS"
    case .stuck: "macOS chose something else"
    case .died: "Could not change, nothing was kept"
    }
  }

  package static func question(_ wish: Wish) -> String {
    let modes = wish.changes.compactMap(\.mode)
    guard wish.changes.count == 1, let mode = modes.first else { return "Keep this arrangement?" }
    let rate = mode.refreshRate > 0 ? " at \(rate(mode.refreshRate))" : ""
    return "Keep \(size(mode.size))\(rate)?"
  }

  package static func countdown(_ seconds: Int) -> String { "Goes back in \(seconds) s" }
}
