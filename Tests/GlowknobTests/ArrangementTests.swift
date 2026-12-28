import AppKit
import GlowknobCore
import GlowknobInterface
import Testing

@MainActor
struct ArrangementTests {
  private let left = display(1, "Left")
  private let right = display(2, "Right", current: Desk.sharp, at: Place(x: 2560, y: 0))

  private func moved(_ id: UInt32 = 2, mode: Mode = Desk.sharp) -> Display {
    Display(
      id: id, key: "key 2", name: "Right", list: ModeList(Desk.modes, current: mode),
      place: Place(x: -2560, y: 0))
  }

  private func saved(_ stage: Stage) throws {
    try stage.click(stage.item("Arrangement", "Save"))
  }

  @Test func putsBackWhatWasMovedWithoutAQuestion() throws {
    let stage = Stage([left, right])
    #expect(try !stage.item("Arrangement", "Put Back").isEnabled)
    try saved(stage)
    #expect(try !stage.item("Arrangement", "Put Back").isEnabled)
    // The numbers are new after a display was connected again.
    stage.displays.all = [left, moved(9)]
    try stage.click(stage.item("Arrangement", "Put Back"))
    let wish = try #require(stage.trials.wishes.first)
    #expect(wish.seconds == nil)
    #expect(
      wish.changes == [
        Change(display: 1, mode: nil, place: Place(x: 0, y: 0)),
        Change(display: 9, mode: nil, place: Place(x: 2560, y: 0)),
      ])
  }

  @Test func asksWhenAModeChanges() throws {
    let stage = Stage([left, right])
    try saved(stage)
    stage.displays.all = [left, moved(mode: Desk.plain)]
    try stage.click(stage.item("Arrangement", "Put Back"))
    #expect(stage.trials.wishes.first?.seconds == 15)
    try stage.hear(.on)
    #expect(stage.shown.last?.display == 2)
    #expect(stage.trials.wishes.first.map(Words.question) == "Keep this arrangement?")
  }

  @Test func comesBackByItselfOnlyWhenWanted() throws {
    let stage = Stage([left, right])
    try saved(stage)
    func reconnect() {
      stage.displays.all = [left]
      stage.displays.changed()
      stage.displays.all = [left, moved()]
      stage.displays.changed()
      for _ in 0..<3 { stage.later.pass() }
    }
    reconnect()
    #expect(stage.trials.wishes.isEmpty)
    try stage.click(stage.item("Arrangement", "Put Back When Connected"))
    #expect(try stage.item("Arrangement", "Put Back When Connected").state == .on)
    // Somebody who moves a display themselves is left alone.
    stage.displays.changed()
    stage.later.pass()
    #expect(stage.trials.wishes.isEmpty)
    reconnect()
    #expect(stage.trials.wishes.count == 1)
  }

  /// Displays come one after the other, and only the last set counts.
  @Test func waitsUntilTheDisplaysAreCalm() throws {
    let stage = Stage([left, right])
    try saved(stage)
    stage.application.arrangements.putsBack = true
    for all in [[left], [left, moved()]] {
      stage.displays.all = all
      stage.displays.changed()
    }
    stage.later.passFirst()
    #expect(stage.trials.wishes.isEmpty)
    stage.later.passFirst()
    #expect(stage.trials.wishes.count == 1)
  }

  @Test func otherDisplaysHaveTheirOwn() throws {
    let stage = Stage([left, right])
    try saved(stage)
    stage.displays.all = [left, display(3, "Third", at: Place(x: 1, y: 1))]
    #expect(stage.application.arrangements.changes == nil)
    try saved(stage)
    stage.displays.all = [left, moved()]
    #expect(stage.application.arrangements.changes?.count == 2)
    #expect(stage.menu.items.contains { $0.title == "Arrangement" })
    stage.displays.all = [left]
    #expect(!stage.menu.items.contains { $0.title == "Arrangement" })
  }

  /// Mirrors are left to macOS.
  @Test func leavesMirrorsAlone() throws {
    let stage = Stage([left, right])
    try saved(stage)
    stage.displays.all = [
      left,
      Display(
        id: 2, key: "key 2", name: "Right", list: ModeList(Desk.modes, current: Desk.plain),
        isMirror: true),
    ]
    #expect(stage.application.arrangements.changes == nil)
    #expect(try !stage.item("Arrangement", "Save").isEnabled)
  }

  private func arrangements(_ all: [Display], _ storage: FakeStorage) -> Arrangements {
    Arrangements(
      displays: FakeDisplays(all), switcher: Switcher(trials: FakeTrials(), later: FakeLater()),
      storage: storage, later: FakeLater())
  }

  @Test func survivesARestart() throws {
    let stage = Stage([left, right])
    try saved(stage)
    #expect(arrangements([left, moved()], stage.storage).changes?.count == 2)
    #expect(arrangements([left, right], stage.storage).changes == [])
    stage.storage.values["arrangements"] = "nonsense"
    #expect(arrangements([left, right], stage.storage).changes == nil)
  }
}
