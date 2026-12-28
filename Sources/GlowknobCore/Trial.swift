import Foundation

/// Where a display lies between the others, in points.
package struct Place: Sendable, Hashable, Codable {
  package let x: Int
  package let y: Int

  package init(x: Int, y: Int) {
    self.x = x
    self.y = y
  }
}

/// What has to become of one display. What is left out stays as it is.
package struct Change: Sendable, Hashable, Codable {
  package let display: UInt32
  package let mode: Mode?
  package let place: Place?

  package init(display: UInt32, mode: Mode?, place: Place? = nil) {
    self.display = display
    self.mode = mode
    self.place = place
  }
}

extension [Change] {
  /// Whether the displays are like this. What a change leaves out may be anything.
  package func areMet(by now: [Change]) -> Bool {
    allSatisfy { change in
      now.contains { now in
        now.display == change.display
          && change.mode.map { now.mode?.looksLike($0) == true } ?? true
          && change.place.map { $0 == now.place } ?? true
      }
    }
  }
}

/// A change of the displays that somebody wants to see before keeping it. Travels as the words of a command.
package struct Wish: Sendable, Equatable, Codable {
  package let changes: [Change]
  /// How long the answer may take. Without a number nobody is asked, which is only right when no mode changes.
  package let seconds: Int?

  package static let word = "try"
  private static let mostSeconds = 60
  private static let mostDisplays = 32
  private static let mostBytes = 32_768
  private static let places = -100_000...100_000

  package init(_ changes: [Change], seconds: Int?) {
    self.changes = changes
    self.seconds = seconds
  }

  package var words: [String] {
    get throws { [Self.word, String(decoding: try JSONEncoder().encode(self), as: UTF8.self)] }
  }

  /// Nothing when these are not the words of a wish that can be granted.
  package init?(words: [String]) {
    guard words.count == 2, words[0] == Self.word, words[1].utf8.count <= Self.mostBytes,
      let wish = try? JSONDecoder().decode(Wish.self, from: Data(words[1].utf8)), wish.isSafe
    else { return nil }
    self = wish
  }

  private var isSafe: Bool {
    guard 1...Self.mostDisplays ~= changes.count,
      Set(changes.map(\.display)).count == changes.count,
      changes.allSatisfy({ change in
        change.place.map { Self.places.contains($0.x) && Self.places.contains($0.y) } ?? true
      })
    else { return false }
    if let seconds { return 1...Self.mostSeconds ~= seconds }
    return changes.allSatisfy { $0.mode == nil }
  }
}

/// What the process that tries a change tells, one word for each line.
package enum TrialNews: String, Sendable, CaseIterable {
  /// The displays show it, and the time runs.
  case on
  case kept
  case back
  /// macOS did not take the change, and everything is as it was.
  case refused
  /// The change was kept or put back, and macOS says that the displays show something else.
  case stuck
}

package enum TrialAnswer: Sendable, Equatable {
  case keep
  /// Somebody wants it back, or whoever asked for the change is gone.
  case goBack
  case silence
}

/// What a trial needs from macOS and from whoever started it.
package protocol TrialMachine {
  /// The displays that are connected, as macOS has them now, each with its mode and its place.
  func current() -> [Change]
  func modes(of display: UInt32) -> [Mode]
  /// Makes all the changes at once. What does not last is taken back by macOS as soon as this process ends, however it
  /// ends.
  func set(_ changes: [Change], lasting: Bool) -> Bool
  /// Whether the displays are like this within the time that a change may take.
  func shows(_ changes: [Change]) -> Bool
  func answer(within seconds: Int) -> TrialAnswer
  func tell(_ news: TrialNews)
}

/// Shows a change, and takes it back unless somebody says in time that it can be seen.
package enum Trial {
  package static func run(_ wish: Wish, on machine: some TrialMachine) -> TrialNews {
    let news = decide(wish, machine)
    machine.tell(news)
    return news
  }

  private static func decide(_ wish: Wish, _ machine: some TrialMachine) -> TrialNews {
    let before = machine.current()
    let connected = Set(before.map(\.display))
    let changes = wish.changes.compactMap { found($0, connected, machine) }
    // Half of an arrangement is none.
    guard changes.count == wish.changes.count else { return .refused }
    guard machine.set(changes, lasting: false), machine.shows(changes) else {
      return goBack(to: before, machine) ? .refused : .stuck
    }
    if let seconds = wish.seconds {
      machine.tell(.on)
      guard machine.answer(within: seconds) == .keep else {
        return goBack(to: before, machine) ? .back : .stuck
      }
    }
    if machine.set(changes, lasting: true), machine.shows(changes) { return .kept }
    _ = goBack(to: before, machine)
    return .stuck
  }

  /// The same change with a mode that the display has now, and only with displays that are there.
  private static func found(
    _ change: Change, _ connected: Set<UInt32>, _ machine: some TrialMachine
  ) -> Change? {
    guard connected.contains(change.display) else { return nil }
    guard let wanted = change.mode else { return change }
    let same = machine.modes(of: change.display).filter { $0.looksLike(wanted) }
    guard let mode = same.first(where: { $0.id == wanted.id }) ?? same.first else { return nil }
    return Change(display: change.display, mode: mode, place: change.place)
  }

  private static func goBack(to before: [Change], _ machine: some TrialMachine) -> Bool {
    // A display that was pulled out in the meantime cannot go back, and must not keep the others from it.
    let connected = Set(machine.current().map(\.display))
    let before = before.filter { connected.contains($0.display) }
    // Asking `shows` first would wait for something that nobody has asked for yet.
    if before.areMet(by: machine.current()) { return true }
    return machine.set(before, lasting: false) && machine.shows(before)
  }
}
