import CoreGraphics
import Foundation
import GlowknobCore
import GlowknobSystem
import Testing

/// Looks for the cables in the registry of this Mac, opens none of them and sends nothing.
@MainActor
struct WireTests {
  @Test func everyCableBelongsToOneDisplay() {
    let wires = SystemWires()
    let displays = SystemDisplays().all.map(\.id)
    let paths = displays.compactMap(wires.path)
    #expect(Set(paths).count == paths.count)
    for display in displays where CGDisplayIsBuiltin(display) != 0 {
      #expect(wires.path(to: display) == nil)
    }
    #expect(wires.path(to: 0xdead) == nil)
    #expect(wires.wire(to: 0xdead) == nil)
  }

  /// The light of a real display is nobody's business here, so this runs on workers only.
  @Test(.enabled(if: ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true"))
  func theLightIsWithinItsRange() {
    let light = SystemOwnLight()
    for display in SystemDisplays().all {
      if let level = light.level(of: display.id) { #expect(0...1 ~= level) }
    }
    #expect(light.level(of: 0xdead) == nil)
  }
}
