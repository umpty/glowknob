/// A mode that somebody wants to see on a display before keeping it. Travels as the words of a command.
package struct ModeWish: Sendable, Equatable {
  package let display: UInt32
  package let mode: Mode
  /// How long the answer may take.
  package let seconds: Int

  package static let word = "try-mode"
  private static let mostSeconds = 60

  package init(display: UInt32, mode: Mode, seconds: Int) {
    self.display = display
    self.mode = mode
    self.seconds = seconds
  }

  package var words: [String] {
    [
      Self.word, "\(display)", "\(mode.id)", "\(mode.width)", "\(mode.height)",
      "\(mode.pixelWidth)", "\(mode.pixelHeight)", "\(mode.refreshRate)", "\(seconds)",
    ]
  }

  /// Nothing when these are not the words of a wish.
  package init?(words: [String]) {
    guard words.count == 9, words[0] == Self.word, let display = UInt32(words[1]),
      let id = Int32(words[2]), let refreshRate = Double(words[7]), refreshRate.isFinite,
      let seconds = Int(words[8]), 1...Self.mostSeconds ~= seconds
    else { return nil }
    let sides = words[3...6].compactMap { Int($0) }.filter { $0 > 0 }
    guard sides.count == 4 else { return nil }
    self.init(
      display: display,
      mode: Mode(
        id: id, width: sides[0], height: sides[1], pixelWidth: sides[2], pixelHeight: sides[3],
        refreshRate: refreshRate),
      seconds: seconds)
  }
}

/// What the process that tries a mode tells, one word for each line.
package enum TrialNews: String, Sendable, CaseIterable {
  /// The display shows it, and the time runs.
  case on
  case kept
  case back
  /// macOS did not take the mode, and everything is as it was.
  case refused
  /// The mode was kept or put back, and macOS says that the display shows another one.
  case stuck
}

package enum TrialAnswer: Sendable, Equatable {
  case keep
  /// Somebody wants it back, or whoever asked for the mode is gone.
  case goBack
  case silence
}

/// What a trial needs from macOS and from whoever started it.
package protocol TrialMachine {
  func modes(of display: UInt32) -> [Mode]
  /// Read from macOS, not remembered.
  func current(of display: UInt32) -> Mode?
  /// A mode that does not last is taken back by macOS as soon as this process ends, however it ends.
  func set(_ mode: Mode, on display: UInt32, lasting: Bool) -> Bool
  /// Whether the display shows the mode within the time that a change may take.
  func shows(_ mode: Mode, on display: UInt32) -> Bool
  func answer(within seconds: Int) -> TrialAnswer
  func tell(_ news: TrialNews)
}

/// Shows a mode, and takes it back unless somebody says in time that it can be seen.
package enum Trial {
  package static func run(_ wish: ModeWish, on machine: some TrialMachine) -> TrialNews {
    let news = decide(wish, machine)
    machine.tell(news)
    return news
  }

  private static func decide(_ wish: ModeWish, _ machine: some TrialMachine) -> TrialNews {
    let display = wish.display
    let same = machine.modes(of: display).filter { $0.looksLike(wish.mode) }
    guard let before = machine.current(of: display),
      let mode = same.first(where: { $0.id == wish.mode.id }) ?? same.first
    else { return .refused }
    guard machine.set(mode, on: display, lasting: false), machine.shows(mode, on: display) else {
      return goBack(to: before, display, machine) ? .refused : .stuck
    }
    machine.tell(.on)
    guard machine.answer(within: wish.seconds) == .keep else {
      return goBack(to: before, display, machine) ? .back : .stuck
    }
    if machine.set(mode, on: display, lasting: true), machine.shows(mode, on: display) {
      return .kept
    }
    _ = goBack(to: before, display, machine)
    return .stuck
  }

  private static func goBack(
    to mode: Mode, _ display: UInt32, _ machine: some TrialMachine
  ) -> Bool {
    if machine.current(of: display)?.looksLike(mode) == true { return true }
    return machine.set(mode, on: display, lasting: false) && machine.shows(mode, on: display)
  }
}
