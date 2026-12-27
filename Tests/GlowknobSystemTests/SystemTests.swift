import CoreGraphics
import Foundation
import GlowknobCore
import GlowknobSystem
import Testing

/// Reads the displays of this Mac and changes nothing.
@MainActor
struct SystemTests {
  @Test func listsWhatMacOSLists() {
    let displays = SystemDisplays().all
    var count: UInt32 = 0
    // SAFETY: only the number is asked for, so there is no list to write to.
    _ = unsafe CGGetOnlineDisplayList(0, nil, &count)
    #expect(displays.count == Int(count))
    for display in displays {
      #expect(!display.name.isEmpty)
      #expect(display.list.modes.contains(display.list.current))
      #expect(SystemTrialMachine().current(of: display.id) == display.list.current)
    }
  }

  @Test func anUnknownDisplayHasNothing() {
    let machine = SystemTrialMachine()
    #expect(machine.current(of: 0xdead) == nil)
    #expect(machine.modes(of: 0xdead).isEmpty)
    let wish = ModeWish(
      display: 0xdead,
      mode: Mode(
        id: 1, width: 1, height: 1, pixelWidth: 1, pixelHeight: 1, refreshRate: 60),
      seconds: 1)
    #expect(Trial.run(wish, on: machine) == .refused)
  }
}
