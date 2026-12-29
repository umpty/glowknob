import GlowknobCore
import Testing

@MainActor
struct ShadeTests {
  private let surface = FakeSurface()
  private let shade: Shade

  init() { shade = Shade(surface: surface) }

  @Test func keepsTheColoursOfTheProfile() {
    shade.set(0.5, on: 1)
    #expect(surface.tables[1] == FakeSurface.profile.dimmed(to: 0.5))
    #expect(surface.covers.isEmpty)
  }

  /// Dimming twice must not add up.
  @Test func startsFromTheProfileEachTime() {
    for share in [0.9, 0.7, 0.8] { shade.set(share, on: 1) }
    #expect(surface.tables[1]?.isNear(FakeSurface.profile.dimmed(to: 0.8)) == true)
    shade.set(1, on: 1)
    #expect(surface.tables[1] == FakeSurface.profile)
  }

  @Test(arguments: [0, -4, 0.001, -Double.infinity])
  func neverGoesBlack(share: Double) {
    shade.set(share, on: 1)
    #expect((surface.top(of: 1) ?? 0) >= 0.149)
  }

  @Test(arguments: [Double.nan, .infinity, 7])
  func nonsenseIsFullLight(share: Double) {
    shade.set(share, on: 1)
    #expect(surface.changes == 0)
  }

  @Test func followsANewProfile() {
    shade.set(0.5, on: 1)
    let other = Curves(red: [0, 0.5, 1], green: [0, 0.5, 1], blue: [0, 0.3, 0.7])
    surface.tables[1] = other
    shade.set(0.5, on: 1)
    #expect(surface.tables[1] == other.dimmed(to: 0.5))
    surface.tables[1] = other
    shade.clearAll()
    #expect(surface.tables[1] == other)
  }

  /// A display that fades out has curves that are nearly black. They are not its profile.
  @Test func doesNotTakeAFadeForAProfile() {
    shade.set(0.5, on: 1)
    surface.tables[1] = FakeSurface.profile.dimmed(to: 0.05)
    shade.set(0.6, on: 1)
    #expect(surface.tables[1] == FakeSurface.profile.dimmed(to: 0.6))
    surface.tables[2] = FakeSurface.profile.dimmed(to: 0)
    shade.set(0.5, on: 2)
    #expect(surface.top(of: 2) == 0.5)
  }

  @Test(arguments: [true, false])
  func coversWhatTakesNoCurves(refuses: Bool) {
    if refuses { surface.refuses = true } else { surface.ignores = true }
    shade.set(0.25, on: 1)
    #expect(surface.covers == [1: 0.75])
    surface.refuses = false
    surface.ignores = false
    shade.set(0.25, on: 1)
    #expect(surface.covers.isEmpty)
    #expect(surface.top(of: 1) == 0.25)
  }

  /// The warm colours of another program stay: only the brightest colour tells a fade from a profile.
  @Test func keepsAWarmProfile() {
    let warm = Curves(red: [0, 0.5, 1], green: [0, 0.35, 0.7], blue: [0, 0.15, 0.3])
    surface.tables[1] = warm
    shade.set(0.6, on: 1)
    #expect(surface.tables[1] == warm.dimmed(to: 0.6))
    shade.set(1, on: 1)
    #expect(surface.tables[1] == warm)
  }

  @Test func leavesNothingBehind() {
    shade.set(0.3, on: 1)
    surface.refuses = true
    shade.set(0.3, on: 2)
    #expect(surface.covers.count == 1)
    surface.refuses = false
    shade.clearAll()
    #expect(surface.covers.isEmpty)
    #expect(surface.tables[1] == FakeSurface.profile)
  }

  @Test func forgetsWhatIsGone() {
    surface.refuses = true
    shade.set(0.3, on: 1)
    shade.forget(allBut: [2])
    #expect(surface.covers.isEmpty)
  }
}

@MainActor
struct LightsTests {
  private let surface = FakeSurface()
  private let storage = FakeStorage()
  private let later = FakeLater()
  private let displays = FakeDisplays([display(1), display(2, "Other")])

  private let light = FakeLight()

  private func lights() -> Lights {
    Lights(
      shade: Shade(surface: surface), controls: Controls(wires: FakeWires(), light: light),
      displays: displays, storage: storage, later: later)
  }

  @Test func remembersEachDisplay() {
    lights().set(0.5, on: displays.all[0])
    let again = lights()
    #expect(abs(again.level(of: displays.all[0]) - 0.5) < 0.001)
    #expect(again.level(of: displays.all[1]) == 1)
    surface.tables = [:]
    again.settle()
    #expect(abs((surface.top(of: 1) ?? 0) - 0.575) < 0.001)
  }

  /// One slider for both: the light of the display above a quarter, and the shade below it.
  @Test func theLightOfTheDisplayComesFirst() {
    light.levels[1] = 0.5
    let lights = lights()
    let first = displays.all[0]
    #expect(abs(lights.level(of: first) - 0.5833) < 0.001)
    lights.set(0.25, on: first)
    #expect(light.levels[1] == 0.1)
    #expect(surface.changes == 0)
    #expect(lights.level(of: first) == 0.25)
    later.pass()
    lights.set(0, on: first)
    #expect(light.levels[1] == 0.1)
    #expect(surface.top(of: 1) == 0.15)
    #expect(lights.level(of: first) == 0)
    later.pass()
    later.pass()
    lights.set(1, on: first)
    #expect(light.levels[1] == 1)
    #expect(surface.top(of: 1) == 1)
  }

  /// A drag sends hundreds of values. The display gets the first, the last, and few between.
  @Test func holdsBackABurst() {
    let lights = lights()
    for step in 0..<200 { lights.set(1 - Double(step) / 400, on: displays.all[0]) }
    #expect(surface.changes == 0)
    later.pass()
    #expect(surface.changes == 1)
    #expect(abs(lights.level(of: displays.all[0]) - (1 - 199.0 / 400)) < 0.001)
    later.pass()
    lights.set(0.2, on: displays.all[0])
    #expect(surface.changes == 2)
  }

  /// macOS sets the profile again some time after a change of the mode.
  @Test func isDarkAlsoWhenTheProfileComesLate() {
    let lights = lights()
    lights.set(0, on: displays.all[0])
    later.pass()
    later.pass()
    lights.settle()
    surface.tables = [:]
    #expect(surface.top(of: 1) == 1)
    later.passFirst()
    #expect(surface.top(of: 1) == 0.15)
  }

  @Test func aDisplayThatComesBackIsAsDarkAsItWas() {
    let lights = lights()
    let first = displays.all
    lights.set(0, on: first[0])
    displays.all = [first[1]]
    lights.settle()
    surface.tables = [:]
    displays.all = first
    lights.settle()
    #expect(surface.top(of: 1) == 0.15)
  }

  @Test func readsOnlyWhatMakesSense() {
    storage.values["light"] = ["1": 7, "2": "x", "3": 0.01] as [String: Any]
    #expect(displays.all.map(lights().level) == [1, 1])
    storage.values["light"] = "nonsense"
    #expect(displays.all.map(lights().level) == [1, 1])
    lights().set(.nan, on: displays.all[0])
    #expect(lights().level(of: displays.all[0]) == 1)
  }
}
