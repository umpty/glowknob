import GlowknobCore
import Testing

struct ModeTests {
  private let list = ModeList(Desk.modes, current: Desk.plain)

  @Test func everySizeOnceWithTheMostRoomFirst() {
    #expect(
      list.sizes == [Desk.sharp.size, Desk.plain.size, Desk.large.size])
    #expect(list.nativeSizes == [Desk.plain.size])
  }

  @Test func leavesOutWhatIsUnfitUnlessItIsInUse() {
    #expect(!list.modes.contains(Desk.unfit))
    #expect(ModeList(Desk.modes, current: Desk.unfit).modes.contains(Desk.unfit))
  }

  @Test func ratesAreOfTheSizeInUse() {
    #expect(list.rates == [Desk.fast, Desk.plain, Desk.film])
    #expect(ModeList(Desk.modes, current: Desk.sharp).rates == [Desk.sharp])
  }

  @Test func theModeInUseStandsForItsTwin() {
    #expect(ModeList(Desk.modes, current: Desk.twin).rates.contains(Desk.twin))
    #expect(!ModeList(Desk.modes, current: Desk.twin).rates.contains(Desk.plain))
  }

  @Test func aSizeKeepsTheRefreshRate() {
    #expect(list.mode(for: Desk.large.size) == Desk.largeSlow)
    #expect(ModeList(Desk.modes, current: Desk.fast).mode(for: Desk.large.size) == Desk.large)
  }

  @Test func aSizeTakesTheNextSlowerRate() {
    let odd = mode(20, 1920, 1080, at: 100)
    #expect(ModeList(Desk.modes + [odd], current: odd).mode(for: Desk.large.size) == Desk.largeSlow)
    let slow = mode(21, 1920, 1080, at: 24)
    #expect(
      ModeList(Desk.modes + [slow], current: slow).mode(for: Desk.large.size) == Desk.largeSlow)
    #expect(list.mode(for: Size(width: 1, height: 1, isSharp: false)) == nil)
  }

  @Test func displaysOfOneNameAreNumbered() {
    let all = Display.numbered([display(1), display(2, "Other"), display(3)])
    #expect(all.map(\.name) == ["Desk 1", "Other", "Desk 2"])
  }

  @Test(arguments: [
    ("", "Display"), ("\u{202e}\n", "Display"), ("A\nB\u{7}  C", "A B C"),
    (String(repeating: "x", count: 100), String(repeating: "x", count: 47) + "…"),
  ])
  func aNameCannotDeceive(name: String, shown: String) { #expect(name.shown == shown) }

  @Test func words() {
    #expect(Words.rate(59.940_06) == "59.94 Hz")
    #expect(Words.rate(120) == "120 Hz")
    #expect(Words.size(Desk.plain.size) == "2560 × 1440")
    let silent = Wish([Change(display: 1, mode: mode(9, 800, 600, at: 0))], seconds: 15)
    #expect(Words.question(silent) == "Keep 800 × 600?")
    #expect(
      Words.question(Wish([Change(display: 1, mode: Desk.fast)], seconds: 15))
        == "Keep 2560 × 1440 at 144 Hz?")
  }
}
