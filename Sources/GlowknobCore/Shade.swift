/// What a display makes of each strength of a colour, from 0 to 1.
package struct Curves: Sendable, Equatable {
  package let red: [Float]
  package let green: [Float]
  package let blue: [Float]

  /// Displays keep fewer steps than a `Float` has.
  private static let step: Float = 0.01
  /// No real profile takes half of the light of its brightest colour. A table that does was read while the display was
  /// fading. The other colours may be lower: a warm profile has a blue of 0.3.
  private static let least: Float = 0.5

  package init(red: [Float], green: [Float], blue: [Float]) {
    (self.red, self.green, self.blue) = (red, green, blue)
  }

  package static func straight(_ count: Int) -> Curves {
    let line = (0..<max(count, 2)).map { Float($0) / Float(max(count, 2) - 1) }
    return Curves(red: line, green: line, blue: line)
  }

  private var all: [[Float]] { [red, green, blue] }

  package var isPlausible: Bool { all.contains { $0.max() ?? 0 >= Self.least } }

  package func dimmed(to share: Double) -> Curves {
    Curves(
      red: red.map { $0 * Float(share) }, green: green.map { $0 * Float(share) },
      blue: blue.map { $0 * Float(share) })
  }

  package func isNear(_ other: Curves) -> Bool {
    zip(all, other.all).allSatisfy { mine, theirs in
      mine.count == theirs.count && zip(mine, theirs).allSatisfy { abs($0 - $1) < Self.step }
    }
  }
}

/// The two ways to make a picture darker than the display can. macOS takes both back when this process ends.
@MainActor
package protocol Surface: AnyObject {
  func curves(of display: UInt32) -> Curves?
  func set(_ curves: Curves, on display: UInt32) -> Bool
  /// Lays black of this opacity over the display. Zero takes it away.
  func cover(_ display: UInt32, opacity: Double)
  /// Makes a display black until it is clicked, which only calls `clicked`.
  func blacken(_ display: UInt32, _ isBlack: Bool)
  var clicked: (UInt32) -> Void { get set }
}

/// Dims through the curves of a display, and with a layer over it where the curves are not taken.
@MainActor
package final class Shade {
  /// Below this nobody could find the way back.
  package static let darkest = 0.15

  private struct Applied {
    let base: Curves
    let curves: Curves
  }

  private let surface: any Surface
  private var applied: [UInt32: Applied] = [:]
  private var covered: Set<UInt32> = []

  package init(surface: any Surface) { self.surface = surface }

  /// Shows this share of the light, also when the display lost what was set before.
  package func set(_ share: Double, on display: UInt32) {
    let share = min(1, max(Self.darkest, share.isFinite ? share : 1))
    guard share < 1 else { return clear(display) }
    let base = base(of: display)
    let curves = base.dimmed(to: share)
    if surface.set(curves, on: display), surface.curves(of: display)?.isNear(curves) == true {
      applied[display] = Applied(base: base, curves: curves)
      uncover(display)
    } else {
      applied[display] = nil
      _ = surface.set(base, on: display)
      covered.insert(display)
      surface.cover(display, opacity: 1 - share)
    }
  }

  package func clearAll() { for display in Set(applied.keys).union(covered) { clear(display) } }

  /// Displays that are gone take their curves with them.
  package func forget(allBut displays: Set<UInt32>) {
    applied = applied.filter { displays.contains($0.key) }
    for display in covered.subtracting(displays) { uncover(display) }
  }

  private func clear(_ display: UInt32) {
    uncover(display)
    guard let old = applied.removeValue(forKey: display) else { return }
    // Somebody else may have set new ones since, and those stay.
    if surface.curves(of: display)?.isNear(old.curves) == true {
      _ = surface.set(old.base, on: display)
    }
  }

  private func uncover(_ display: UInt32) {
    if covered.remove(display) != nil { surface.cover(display, opacity: 0) }
  }

  /// The curves without this program. They change when a mode or a profile is chosen.
  private func base(of display: UInt32) -> Curves {
    guard let now = surface.curves(of: display) else { return .straight(256) }
    if let old = applied[display], now.isNear(old.curves) { return old.base }
    return now.isPlausible ? now : applied[display]?.base ?? .straight(now.red.count)
  }
}
