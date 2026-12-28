import GlowknobCore
import GlowknobInterface
import Testing

/// What brings a display back to normal when nobody can see it.
@MainActor
struct SafetyTests {
  private func dim(_ stage: Stage) {
    stage.application.lights.set(0, on: stage.displays.all[0])
    stage.later.pass()
  }

  private func level(_ stage: Stage) -> Double {
    stage.application.lights.level(of: stage.displays.all[0])
  }

  /// The next start. The process before it is gone unless it is said to be there.
  private func next(after stage: Stage, alive: Bool = false, boot: Int = 7) -> Stage {
    let next = Stage()
    next.storage.values = stage.storage.values
    next.process = stage.process + 1
    next.boot = boot
    if alive { next.alive = [stage.process] }
    return next
  }

  @Test func darknessIsRememberedAfterAnEndThatWasMeant() {
    let first = Stage()
    dim(first)
    first.application.end()
    #expect(level(next(after: first)) == 0)
  }

  /// A kill or a power cut may leave the display dark with nobody there to say so.
  @Test func darknessIsLostAfterAnEndThatWasNot() {
    let first = Stage()
    dim(first)
    let second = next(after: first)
    #expect(level(second) == 1)
    #expect(second.storage.values["light"] == nil)
  }

  @Test func theWayBackSurvivesAnotherCrash() {
    let first = Stage()
    dim(first)
    let second = next(after: first)
    #expect(level(second) == 1)
    dim(second)
    #expect(level(next(after: second)) == 1)
  }

  @Test func aKeyHeldAtTheStartBeginsWithoutIt() {
    let first = Stage()
    dim(first)
    first.application.end()
    let second = next(after: first)
    second.safeStart = true
    #expect(level(second) == 1)
  }

  /// Another user of the Mac must not get a dark display from a program that is still running behind them.
  @Test func leavingTheSessionGivesEverythingBack() {
    let stage = Stage([display(1, "Left"), display(2, "Right")])
    stage.application.lights.set(0, on: stage.displays.all[0])
    stage.surface.refuses = false
    stage.application.blackout.toggle(2)
    stage.later.pass()
    #expect(stage.surface.top(of: 1) == 0.15)
    stage.application.suspend()
    #expect(stage.surface.top(of: 1) == 1)
    #expect(stage.surface.black.isEmpty)
    stage.application.resume()
    #expect(stage.surface.top(of: 1) == 0.15)
    #expect(stage.surface.black.isEmpty)
  }

  @Test func leavingTheSessionUncoversWhatTakesNoCurves() {
    let stage = Stage()
    stage.surface.refuses = true
    stage.application.lights.set(0, on: stage.displays.all[0])
    #expect(!stage.surface.covers.isEmpty)
    stage.application.suspend()
    #expect(stage.surface.covers.isEmpty)
  }

  private func reset(_ stage: Stage, _ wire: FakeWire?) async {
    stage.wires.wires[1] = wire
    await Reset.run(
      controls: stage.application.controls, light: stage.light, displays: stage.displays,
      storage: stage.storage)
  }

  @Test func resetForgetsAndBringsTheLightUp() async {
    let stage = Stage()
    dim(stage)
    let wire = FakeWire([.brightness: 10, .contrast: 30, .volume: 0, .input: 0x11])
    await reset(stage, wire)
    #expect(stage.storage.values["light"] == nil && stage.storage.values["running"] == nil)
    #expect(wire.values[.brightness] == 50 && wire.values[.contrast] == 50)
    #expect(wire.values[.volume] == 0 && wire.values[.input] == 0x11)
  }

  @Test func resetLeavesWhatIsBrightEnough() async {
    let stage = Stage()
    let wire = FakeWire([.brightness: 80, .contrast: 51])
    await reset(stage, wire)
    #expect(wire.changes == 0)
  }

  @Test func resetBringsUpTheLightOfMacOSToo() async {
    let stage = Stage()
    stage.light.levels[1] = 0.1
    await reset(stage, nil)
    #expect(stage.light.levels[1] == 0.5)
  }

  @Test func resetSendsNothingToADisplayThatDoesNotAnswer() async {
    let stage = Stage()
    let wire = FakeWire([.brightness: 10], fault: .silent)
    await reset(stage, wire)
    #expect(wire.changes == 0)
  }

  /// A new version takes over from the old one, which ends a moment later.
  @Test func aCopyThatStillRunsIsNoCrash() {
    let first = Stage()
    dim(first)
    let second = next(after: first, alive: true)
    #expect(level(second) == 0)
  }

  @Test func theOldCopyEndingLeavesTheMarkOfTheNewOne() {
    let first = Stage()
    dim(first)
    let second = next(after: first, alive: true)
    _ = second.application
    #expect(second.storage.values["running"] as? String == "7.101")
    first.storage.values = second.storage.values
    first.application.end()
    #expect(first.storage.values["running"] as? String == "7.101")
  }

  /// A process number can come again after the Mac was off.
  @Test func anotherStartOfTheMacMeansACut() {
    let first = Stage()
    dim(first)
    let second = next(after: first, alive: true, boot: 8)
    #expect(level(second) == 1)
  }

  @Test func theDarknessDoesNotComeBackWhileSomebodyElseUsesTheDisplays() {
    let stage = Stage()
    stage.application.start()
    stage.application.lights.set(0, on: stage.displays.all[0])
    #expect(stage.surface.top(of: 1) == 0.15)
    stage.application.suspend()
    stage.displays.changed()
    stage.later.pass()
    stage.later.pass()
    stage.later.pass()
    #expect(stage.surface.top(of: 1) == 1)
    stage.application.lights.set(0, on: stage.displays.all[0])
    stage.later.pass()
    #expect(stage.surface.top(of: 1) == 1)
    stage.application.resume()
    #expect(stage.surface.top(of: 1) == 0.15)
  }
}
