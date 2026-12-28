/// Displays that are black on purpose while somebody works on another one. macOS takes the black away when this process
/// ends.
@MainActor
package final class Blackout {
  package private(set) var black: Set<UInt32> = []
  private let surface: any Surface
  private let displays: any Displays

  package init(surface: any Surface, displays: any Displays) {
    self.surface = surface
    self.displays = displays
    surface.clicked = { [weak self] in self?.end($0) }
  }

  /// One display always stays, and a mirror does not count as one.
  package func isPossible(on display: UInt32) -> Bool {
    black.contains(display)
      || displays.all.contains { $0.id != display && !black.contains($0.id) && !$0.isMirror }
  }

  package func toggle(_ display: UInt32) {
    if black.contains(display) { return end(display) }
    guard isPossible(on: display), displays.all.contains(where: { $0.id == display }) else {
      return
    }
    black.insert(display)
    surface.blacken(display, true)
  }

  /// Lays the black again where displays moved, and ends it when nobody could see anything.
  package func settle() {
    let all = displays.all
    for display in black where !all.contains(where: { $0.id == display }) { end(display) }
    if all.allSatisfy({ black.contains($0.id) || $0.isMirror }) { endAll() }
    for display in black { surface.blacken(display, true) }
  }

  package func endAll() { for display in black { end(display) } }

  private func end(_ display: UInt32) {
    if black.remove(display) != nil { surface.blacken(display, false) }
  }
}
