import GlowknobCore
import Testing

struct TrialTests {
  private let wish = ModeWish(display: 1, mode: Desk.sharp, seconds: 15)

  @Test func keepsWhatSomebodySaw() {
    let machine = FakeMachine()
    machine.answer = .keep
    #expect(Trial.run(wish, on: machine) == .kept)
    #expect(machine.told == [.on, .kept])
    #expect(machine.lasting == Desk.sharp)
    #expect(machine.seconds == 15)
  }

  /// Nothing may last before the answer: a crash at this moment has to be harmless.
  @Test(arguments: [TrialAnswer.silence, .goBack])
  func goesBackWithoutAYes(answer: TrialAnswer) {
    let machine = FakeMachine()
    machine.answer = answer
    #expect(Trial.run(wish, on: machine) == .back)
    #expect(machine.asked == Desk.sharp)
    #expect(machine.shown == Desk.plain)
    #expect(machine.lasting == Desk.plain)
    #expect(machine.told == [.on, .back])
  }

  @Test(arguments: [FakeMachine.Fault.refuses, .ignores, .choosesAnother])
  func neverAsksAboutAModeThatIsNotThere(fault: FakeMachine.Fault) {
    let machine = FakeMachine()
    machine.fault = fault
    machine.answer = .keep
    #expect(Trial.run(wish, on: machine) == .refused)
    #expect(machine.asked == nil)
    #expect(machine.shown == Desk.plain)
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
    #expect(other.shown == Desk.plain)
  }

  @Test func refusesWhatIsNotThere() {
    let machine = FakeMachine()
    #expect(
      Trial.run(ModeWish(display: 2, mode: Desk.sharp, seconds: 15), on: machine) == .refused)
    #expect(
      Trial.run(ModeWish(display: 1, mode: mode(4, 9000, 9000), seconds: 15), on: machine)
        == .refused)
    #expect(machine.shown == Desk.plain)
  }

  @Test func findsAModeByItsLookWhenTheNumbersChanged() {
    let machine = FakeMachine()
    machine.answer = .keep
    let moved = ModeWish(display: 1, mode: mode(99, 2560, 1440, sharp: true), seconds: 15)
    #expect(Trial.run(moved, on: machine) == .kept)
    #expect(machine.shown == Desk.sharp)
  }

  @Test func aWishSurvivesTheCommandLine() {
    let wish = ModeWish(display: 7, mode: mode(3, 1728, 1117, sharp: true, at: 59.94), seconds: 15)
    #expect(ModeWish(words: wish.words) == wish)
  }

  @Test(arguments: [
    [], ["try-mode"], ["other", "1", "2", "3", "4", "5", "6", "60", "15"],
    ["try-mode", "1", "2", "3", "4", "5", "0", "60", "15"],
    ["try-mode", "1", "2", "3", "4", "5", "6", "nan", "15"],
    ["try-mode", "1", "2", "3", "4", "5", "6", "60", "0"],
    ["try-mode", "1", "2", "3", "4", "5", "6", "60", "600"],
    ["try-mode", "1", "2", "3", "4", "5", "6", "60", "15", "more"],
    ["try-mode", "-1", "2", "3", "4", "5", "6", "60", "15"],
    ["try-mode", "1", "2", "99999999999999999999", "4", "5", "6", "60", "15"],
  ])
  func refusesOtherWords(words: [String]) { #expect(ModeWish(words: words) == nil) }
}
