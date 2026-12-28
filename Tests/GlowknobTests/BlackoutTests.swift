import AppKit
import GlowknobCore
import GlowknobInterface
import Testing

@MainActor
struct BlackoutTests {
  private let stage = Stage([display(1, "Left"), display(2, "Right")])

  private func blacks() -> [NSMenuItem] { stage.menu.items.filter { $0.title == "Black" } }

  /// Somebody has to see where the menu is.
  @Test func oneDisplayAlwaysStays() throws {
    let blackout = stage.application.blackout
    try stage.click(try #require(blacks().last))
    #expect(stage.surface.black == [2])
    #expect(blacks().map(\.isEnabled) == [false, true])
    #expect(blacks().map(\.state) == [.off, .on])
    blackout.toggle(1)
    #expect(stage.surface.black == [2])
    stage.displays.all = [display(2, "Right")]
    stage.displays.changed()
    #expect(stage.surface.black.isEmpty)
    #expect(blacks().isEmpty)
  }

  @Test func aMirrorIsNoDisplayToSeeSomethingOn() {
    stage.displays.all[0] = Display(
      id: 1, key: "1", name: "Left", list: ModeList(Desk.modes, current: Desk.plain),
      isMirror: true)
    stage.application.blackout.toggle(2)
    #expect(stage.surface.black.isEmpty)
  }

  @Test func aClickAndTheEndTakeItAway() {
    let blackout = stage.application.blackout
    blackout.toggle(2)
    stage.surface.clicked(2)
    #expect(stage.surface.black.isEmpty && blackout.black.isEmpty)
    blackout.toggle(1)
    stage.application.end()
    #expect(stage.surface.black.isEmpty)
    blackout.toggle(7)
    #expect(stage.surface.black.isEmpty)
  }

  @Test func aDisplayThatIsGoneIsNotBlack() {
    stage.displays.all.append(display(3, "Third"))
    stage.application.blackout.toggle(3)
    stage.displays.all.removeLast()
    stage.displays.changed()
    #expect(stage.surface.black.isEmpty)
  }
}
