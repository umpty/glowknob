import GlowknobCore
import Testing

struct TrialTests {
  private let wish = Wish([Change(display: 1, mode: Desk.sharp)], seconds: 15)

  @Test func keepsWhatSomebodySaw() {
    let machine = FakeMachine()
    machine.answer = .keep
    #expect(Trial.run(wish, on: machine) == .kept)
    #expect(machine.told == [.on, .kept])
    #expect(machine.lasting[1]?.mode == Desk.sharp)
    #expect(machine.seconds == 15)
  }

  /// Nothing may last before the answer: a crash at this moment has to be harmless.
  @Test(arguments: [TrialAnswer.silence, .goBack])
  func goesBackWithoutAYes(answer: TrialAnswer) {
    let machine = FakeMachine([1, 2])
    let before = machine.shown
    machine.answer = answer
    #expect(Trial.run(wish, on: machine) == .back)
    #expect(machine.asked?[1]?.mode == Desk.sharp)
    #expect(machine.shown == before && machine.lasting == before)
    #expect(!machine.sets.contains(true))
    #expect(machine.waits == 0)
    #expect(machine.told == [.on, .back])
  }

  @Test(arguments: [FakeMachine.Fault.refuses, .ignores, .choosesAnother])
  func neverAsksAboutAModeThatIsNotThere(fault: FakeMachine.Fault) {
    let machine = FakeMachine()
    let before = machine.shown
    machine.fault = fault
    machine.answer = .keep
    #expect(Trial.run(wish, on: machine) == .refused)
    #expect(machine.asked == nil)
    #expect(machine.shown == before)
    #expect(machine.told == [.refused])
  }

  @Test func saysWhenAnotherModeStays() {
    let machine = FakeMachine()
    machine.fault = .neverGoesBack
    #expect(Trial.run(wish, on: machine) == .stuck)
    let other = FakeMachine()
    other.fault = .losesItWhenKept
    other.answer = .keep
    #expect(Trial.run(wish, on: other) == .stuck)
    #expect(other.shown[1]?.mode == Desk.plain)
  }

  /// Half of an arrangement is worse than none.
  @Test func refusesWhatIsNotThere() {
    let machine = FakeMachine()
    let sharp = Change(display: 1, mode: Desk.sharp)
    for changes in [
      [sharp, Change(display: 2, mode: nil, place: Place(x: 1, y: 1))],
      [Change(display: 1, mode: mode(4, 9000, 9000))],
    ] {
      #expect(Trial.run(Wish(changes, seconds: 15), on: machine) == .refused)
    }
    #expect(machine.sets.isEmpty)
  }

  @Test func findsAModeByItsLookWhenTheNumbersChanged() {
    let machine = FakeMachine()
    machine.answer = .keep
    let moved = Change(display: 1, mode: mode(99, 2560, 1440, sharp: true))
    #expect(Trial.run(Wish([moved], seconds: 15), on: machine) == .kept)
    #expect(machine.shown[1]?.mode == Desk.sharp)
  }

  @Test func movesDisplaysWithoutAQuestion() {
    let machine = FakeMachine([1, 2])
    let places = [1, 2].map { Change(display: $0, mode: nil, place: Place(x: 0, y: Int($0) * 100)) }
    #expect(Trial.run(Wish(places, seconds: nil), on: machine) == .kept)
    #expect(machine.told == [.kept])
    #expect(machine.lasting[2]?.place == Place(x: 0, y: 200))
    #expect(machine.lasting[2]?.mode == Desk.plain)
  }

  @Test func aDisplayThatIsPulledOutDoesNotStopTheOthers() {
    let machine = FakeMachine([1, 2])
    machine.pulled = 2
    let both = [1, 2].map { Change(display: $0, mode: Desk.sharp) }
    #expect(Trial.run(Wish(both, seconds: 15), on: machine) == .back)
    #expect(machine.shown[1]?.mode == Desk.plain)
  }

  @Test func aWishSurvivesTheCommandLine() throws {
    let wish = Wish(
      [
        Change(display: 7, mode: mode(3, 1728, 1117, sharp: true, at: 59.94)),
        Change(display: 8, mode: nil, place: Place(x: -1920, y: 40)),
      ], seconds: 15)
    #expect(Wish(words: try wish.words) == wish)
  }

  @Test func refusesOtherWords() throws {
    let place = Change(display: 1, mode: nil, place: Place(x: 0, y: 0))
    let sharp = Change(display: 1, mode: Desk.sharp)
    let unsafe = [
      Wish([], seconds: 15), Wish([sharp], seconds: 0), Wish([sharp], seconds: 600),
      Wish([sharp], seconds: nil), Wish([place, place], seconds: nil),
      Wish([Change(display: 1, mode: nil, place: Place(x: .min, y: 0))], seconds: nil),
      Wish([Change(display: 1, mode: nil, place: Place(x: 3_000_000_000, y: 0))], seconds: nil),
      Wish((0..<40).map { Change(display: $0, mode: nil, place: Place(x: 0, y: 0)) }, seconds: nil),
    ]
    for wish in unsafe { #expect(Wish(words: try wish.words) == nil) }
    for words in [[], ["try"], ["try", "{}"], ["try", "nonsense"], ["other", "{}"]] {
      #expect(Wish(words: words) == nil)
    }
    let good = try Wish([place], seconds: nil).words
    #expect(Wish(words: good) != nil)
    #expect(Wish(words: good + ["more"]) == nil)
    #expect(Wish(words: ["try", good[1] + String(repeating: " ", count: 40_000)]) == nil)
  }
}
