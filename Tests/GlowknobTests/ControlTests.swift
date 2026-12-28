import GlowknobCore
import Synchronization
import Testing

/// The same numbers in every run.
struct Numbers: RandomNumberGenerator {
  var state: UInt64

  mutating func next() -> UInt64 {
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return state ^ state >> 33
  }
}

struct CommandTests {
  /// Written down by hand from the examples in the standard for DDC/CI.
  @Test func theBytesAreThoseOfTheStandard() {
    #expect(Commands.ask(.brightness) == [0x82, 0x01, 0x10, 0xac])
    #expect(Commands.change(.brightness, to: 50) == [0x84, 0x03, 0x10, 0x00, 0x32, 0x9a])
    #expect(Commands.change(.input, to: 0x1234)[3...4] == [0x12, 0x34])
  }

  private let good = FakeWire.reply(0x10, result: 0, value: 0x0132, most: 0x0200)

  @Test func readsAnAnswer() {
    #expect(
      Commands.reply(good, to: .brightness) == .reading(Reading(value: 0x0132, most: 0x0200)))
    #expect(
      Commands.reply(FakeWire.reply(0x10, result: 1, value: 0), to: .brightness) == .unsupported)
    #expect(Commands.reply(FakeWire.reply(0x10, result: 7, value: 0), to: .brightness) == .silent)
    var odd = good
    odd[1] = 0x51
    #expect(
      Commands.reply(odd, to: .brightness) == .reading(Reading(value: 0x0132, most: 0x0200)))
  }

  /// One wrong byte anywhere, and it is no answer.
  @Test func refusesEveryChangedByte() {
    for place in good.indices {
      for bit in 0..<8 {
        var bytes = good
        bytes[place] ^= 1 << bit
        #expect(Commands.reply(bytes, to: .brightness) == .silent)
      }
    }
    #expect(Commands.reply(good, to: .contrast) == .silent)
  }

  @Test func survivesAnyBytes() {
    var random = Numbers(state: 20_261_228)
    for count in 0..<40 {
      for _ in 0..<200 {
        let bytes = (0..<count).map { _ in UInt8.random(in: 0...255, using: &random) }
        for feature in Feature.allCases { _ = Commands.reply(bytes, to: feature) }
      }
    }
  }

  /// A display with few steps would not move at all when a small change is rounded.
  @Test func aKeyMovesAtLeastOneStep() {
    let coarse = Reading(value: 2, most: 5)
    #expect(coarse.share(changedBy: 1.0 / 16) == 0.6)
    #expect(coarse.share(changedBy: -1.0 / 16) == 0.2)
    #expect(Reading(value: 5, most: 5).share(changedBy: 0.1) == 1)
    #expect(Reading(value: 0, most: 5).share(changedBy: -0.1) == 0)
    #expect(Reading(value: 50, most: 100).share(changedBy: 1.0 / 16) == 0.56)
    #expect(Reading(value: 3, most: 0).share(changedBy: 1) == 0)
  }

  @Test func shares() {
    #expect(Reading(value: 30, most: 60).share == 0.5)
    #expect(Reading(value: 300, most: 60).share == 1)
    #expect(Reading(value: 3, most: 0).share == 0)
    #expect(Reading(value: 0, most: 255).value(at: 7) == 255)
    #expect(Reading(value: 0, most: 255).value(at: -7) == 0)
  }
}

struct CableTests {
  private func end(_ name: String, _ isExternal: Bool = true) -> CableEnd {
    CableEnd(
      path: "IOService:/arm-io/\(name)/DCPAVServiceProxy", isExternal: isExternal)
  }

  private let location = "IOService:/arm-io@10F00000/AppleH16GFamilyIO/dispext1@4000000/Shim"

  @Test func followsTheName() {
    let ends = [
      end("disp0:dcpav:0", false), end("dispext0:dcpav:0"), end("dispext1:dcpav:0"),
      end("dispext10:dcpav:0"),
    ]
    #expect(Cable.end(for: location, among: ends, externalDisplays: 3) == 2)
  }

  /// Better no control than the brightness of somebody else.
  @Test func guessesNothing() {
    #expect(Cable.end(for: location, among: [], externalDisplays: 1) == nil)
    #expect(
      Cable.end(for: location, among: [end("dispext0:dcpav:0")], externalDisplays: 1) == nil)
    let twice = [end("dispext1:dcpav:0"), end("dispext1:dcpav:1")]
    #expect(Cable.end(for: location, among: twice, externalDisplays: 1) == nil)
    #expect(Cable.end(for: location, among: [end("a"), end("b")], externalDisplays: 2) == nil)
    #expect(Cable.end(for: location, among: [end("a")], externalDisplays: 2) == nil)
    #expect(
      Cable.end(for: "IOService:/disp0@0/Shim", among: [end("a")], externalDisplays: 1) == nil)
  }

  @Test func oneOfEachBelongsTogether() {
    #expect(
      Cable.end(for: location, among: [end("a", false), end("b")], externalDisplays: 1) == 1)
  }
}

@MainActor
struct ControlTests {
  private let wires = FakeWires()
  private let light = FakeLight()
  private let controls: Controls

  init() { controls = Controls(wires: wires, light: light, pause: { _ in await Task.yield() }) }

  private func connect(_ wire: FakeWire) async -> FakeWire {
    wires.wires[1] = wire
    controls.ask(1)
    await controls.settle()
    return wire
  }

  @Test func readsWhatThereIs() async {
    _ = await connect(FakeWire([.brightness: 40, .input: 0x11]))
    #expect(abs((controls.share(.brightness, of: 1) ?? 0) - 1.0 / 3) < 0.001)
    #expect(controls.share(.contrast, of: 1) == nil)
    #expect(controls.value(.input, of: 1) == 0x11)
  }

  @Test func asksOnlyOnceForWhatIsNotThere() async {
    let wire = await connect(FakeWire([.brightness: 40]))
    #expect(wire.messages.count == 4)
    controls.ask(1)
    await controls.settle()
    #expect(wire.messages.count == 5)
  }

  @Test(arguments: [
    FakeWire.Fault.silent, .echoes, .wrongSum, .zeros,
  ])
  func nothingIsShownThatWasNotSaid(fault: FakeWire.Fault) async {
    let wire = await connect(FakeWire([.brightness: 40, .contrast: 7], fault: fault))
    for feature in Feature.allCases { #expect(controls.value(feature, of: 1) == nil) }
    controls.set(.brightness, to: 0.1, on: 1)
    await controls.settle()
    #expect(wire.changes == 0)
  }

  @Test func anAnswerToAnotherQuestionIsNotTaken() async {
    let wire = await connect(FakeWire([.brightness: 40, .contrast: 70], fault: .answersLate))
    #expect(controls.value(.contrast, of: 1) != 40)
    #expect(wire.changes == 0)
  }

  @Test func asksAgainWhenAnAnswerIsLost() async {
    _ = await connect(FakeWire([.brightness: 40], lost: 2))
    #expect(abs((controls.share(.brightness, of: 1) ?? 0) - 1.0 / 3) < 0.001)
  }

  /// Some displays store each value in memory that wears out.
  @Test func aDragSendsFewValuesAndTheLastOne() async {
    let wire = await connect(FakeWire([.brightness: 100]))
    for step in 0...100 { controls.set(.brightness, to: 1 - Double(step) / 125, on: 1) }
    await controls.settle()
    #expect(wire.values[.brightness] == 28)
    #expect(wire.changes <= 2)
    let before = wire.changes
    controls.set(.brightness, to: 0.2, on: 1)
    await controls.settle()
    #expect(wire.changes == before)
  }

  /// Five values a second at most, whatever a hand does.
  @Test func waitsBetweenTwoValues() async {
    let pauses = Mutex<[Duration]>([])
    let controls = Controls(
      wires: wires, light: light,
      pause: { pause in
        pauses.withLock { $0.append(pause) }
        await Task.yield()
      })
    let wire = FakeWire([.brightness: 100, .contrast: 50])
    wires.wires[1] = wire
    controls.ask(1)
    await controls.settle()
    pauses.withLock { $0 = [] }
    controls.set(.brightness, to: 0.5, on: 1)
    controls.set(.contrast, to: 0.1, on: 1)
    await controls.settle()
    #expect(wire.changes == 2)
    #expect(pauses.withLock { $0.count { $0 >= .milliseconds(200) } } == 2)
  }

  @Test func theLightOfMacOSNeedsNoCable() async {
    light.levels[1] = 0.7
    let wire = await connect(FakeWire([.brightness: 40]))
    #expect(wire.messages.isEmpty)
    #expect(abs((controls.share(.brightness, of: 1) ?? 0) - 2.0 / 3) < 0.001)
    controls.set(.brightness, to: 3, on: 1)
    #expect(light.levels[1] == 1)
    controls.set(.brightness, to: .nan, on: 1)
    #expect(light.levels[1] == 1)
    controls.set(.brightness, to: 0, on: 1)
    #expect(light.levels[1] == 0.1)
    controls.set(.brightness, to: -4, on: 1)
    #expect(light.levels[1] == 0.1)
    #expect(controls.share(.brightness, of: 1) == 0)
    #expect(controls.share(.brightness, of: 1, changedBy: -0.5) == 0)
  }

  @Test func aDisplayThatIsGoneIsForgotten() async {
    let wire = await connect(FakeWire([.brightness: 40]))
    controls.forget(allBut: [])
    controls.set(.brightness, to: 1, on: 1)
    await controls.settle()
    #expect(controls.share(.brightness, of: 1) == nil)
    #expect(wire.changes == 0)
  }

  /// A display that is at its lowest light or contrast may show nothing at all, and nobody can then find the way back.
  @Test func neverSendsLessThanTheFloor() async {
    let wire = await connect(FakeWire([.brightness: 80, .contrast: 80, .volume: 80]))
    controls.set(.brightness, to: 0, on: 1)
    controls.set(.contrast, to: -3, on: 1)
    controls.set(.volume, to: 0, on: 1)
    await controls.settle()
    #expect(wire.values[.brightness] == 10)
    #expect(wire.values[.contrast] == 30)
    #expect(wire.values[.volume] == 0)
    controls.set(.brightness, toValue: 0, on: 1)
    controls.set(.contrast, toValue: 2, on: 1)
    await controls.settle()
    #expect(wire.values[.brightness] == 10)
    #expect(wire.values[.contrast] == 30)
  }

  @Test func theFloorIsTheLeftEndOfTheSlider() async {
    _ = await connect(FakeWire([.brightness: 10, .contrast: 65]))
    #expect(controls.share(.brightness, of: 1) == 0)
    #expect(abs((controls.share(.contrast, of: 1) ?? 0) - 0.5) < 0.001)
    #expect(controls.share(.brightness, of: 1, changedBy: -0.5) == 0)
    #expect((controls.share(.brightness, of: 1, changedBy: 0.5) ?? 0) > 0.4)
  }

  @Test func aDisplayThatLiesAboutItsRangeGetsNothing() async {
    let wire = await connect(FakeWire([.brightness: 200, .contrast: 101, .volume: 100]))
    #expect(controls.value(.brightness, of: 1) == nil)
    #expect(controls.value(.contrast, of: 1) == nil)
    #expect(controls.value(.volume, of: 1) == 100)
    controls.set(.brightness, to: 0.5, on: 1)
    controls.set(.contrast, to: 0.5, on: 1)
    await controls.settle()
    #expect(wire.changes == 0)
  }

  @Test func onlyWhatWasReadIsEverWritten() async {
    let wire = await connect(FakeWire([.brightness: 50]))
    controls.set(.contrast, to: 0.5, on: 1)
    controls.set(.volume, toValue: 3, on: 1)
    controls.set(.input, toValue: 0x11, on: 1)
    await controls.settle()
    #expect(wire.changes == 0)
  }

  /// A display with few steps gets no 0 from a floor that is rounded down.
  @Test(
    arguments: [(1, 1, 1), (3, 1, 1), (4, 1, 2), (14, 2, 5), (100, 10, 30)]
      as [(UInt16, UInt16, UInt16)])
  func theFloorIsRoundedUp(most: UInt16, light: UInt16, contrast: UInt16) async {
    let wire = await connect(
      FakeWire(
        [.brightness: most, .contrast: most], most: [.brightness: most, .contrast: most]))
    controls.set(.brightness, to: 0, on: 1)
    controls.set(.contrast, to: 0, on: 1)
    await controls.settle()
    if most > 1 || wire.values[.brightness] != most {
      #expect(wire.values[.brightness] == light)
      #expect(wire.values[.contrast] == contrast)
    }
    #expect((wire.values[.brightness] ?? 0) >= 1 && (wire.values[.contrast] ?? 0) >= 1)
    controls.set(.brightness, toValue: 0, on: 1)
    controls.set(.contrast, toValue: 0, on: 1)
    await controls.settle()
    #expect((wire.values[.brightness] ?? 0) >= 1 && (wire.values[.contrast] ?? 0) >= 1)
  }

  /// A write that did not get there is not shown as if it had.
  @Test func aRefusedValueIsNotShown() async {
    let wire = await connect(FakeWire([.brightness: 80]))
    wire.refuseChanges()
    var told = 0
    controls.changed = { _ in told += 1 }
    controls.set(.brightness, to: 0.2, on: 1)
    await controls.settle()
    #expect(controls.value(.brightness, of: 1) == 80)
    #expect(told > 0)
  }

  /// Every message to a display waits first, because displays lose messages that come at once.
  @Test func everyMessageWaitsFirst() async {
    let wire = FakeWire([.brightness: 80])
    wires.wires[1] = wire
    let waits = Mutex<[(Duration, Int)]>([])
    let controls = Controls(
      wires: wires, light: light,
      pause: { pause in
        waits.withLock { $0.append((pause, wire.messages.count)) }
        await Task.yield()
      })
    controls.ask(1)
    await controls.settle()
    let asked = wire.messages.count
    let early = waits.withLock { $0 }
    for message in 0..<asked {
      #expect(early.contains { $0.0 == .milliseconds(50) && $0.1 == message })
    }
    waits.withLock { $0 = [] }
    controls.set(.brightness, to: 0.5, on: 1)
    await controls.settle()
    #expect(waits.withLock { $0 }.contains { $0.0 == .milliseconds(50) && $0.1 == asked })
  }
}
