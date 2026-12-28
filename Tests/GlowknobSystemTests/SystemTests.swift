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
    let now = SystemTrialMachine().current()
    for display in displays {
      #expect(!display.name.isEmpty)
      #expect(display.list.modes.contains(display.list.current))
      #expect(
        now.contains(Change(display: display.id, mode: display.list.current, place: display.place)))
    }
  }

  /// Every wish here names a display that does not exist, so nothing is changed.
  @Test func anUnknownDisplayHasNothing() {
    let machine = SystemTrialMachine()
    #expect(machine.modes(of: 0xdead).isEmpty)
    for change in [
      Change(
        display: 0xdead,
        mode: Mode(id: 1, width: 1, height: 1, pixelWidth: 1, pixelHeight: 1, refreshRate: 60)),
      Change(display: 0xdead, mode: nil, place: Place(x: 0, y: 0)),
    ] {
      #expect(Trial.run(Wish([change], seconds: 1), on: machine) == .refused)
    }
  }
}
