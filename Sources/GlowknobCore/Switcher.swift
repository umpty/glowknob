/// The displays as macOS lists them.
@MainActor
package protocol Displays: AnyObject {
  /// Called when a display comes, goes or changes.
  var changed: () -> Void { get set }
  var all: [Display] { get }
}

/// The process that shows a mode. What it began goes back when it ends, unless it said that the mode is kept.
@MainActor
package protocol RunningTrial: AnyObject {
  func answer(_ answer: TrialAnswer)
  /// Ends it at once, also when it is frozen.
  func kill()
}

@MainActor
package protocol Trials: AnyObject {
  /// Calls `heard` for each word of the process, and with nothing when it has ended. Nothing when it cannot start.
  func start(_ wish: Wish, heard: @escaping @MainActor (TrialNews?) -> Void)
    -> (any RunningTrial)?
}

/// Changes displays in three steps: it is shown, somebody says that it can be seen, and only then it is kept.
@MainActor
package final class Switcher {
  package enum State: Equatable {
    case idle
    case starting(Wish)
    /// The mode is on the display and waits for an answer.
    case asking(Wish)
    case ending(Wish)
  }

  package enum Problem: Equatable {
    case refused
    case stuck
    case died
  }

  package static let secondsToAnswer = 15
  /// What the process may take beside the time for the answer.
  package static let patience = Duration.seconds(20)

  package private(set) var state = State.idle { didSet { if state != oldValue { changed() } } }
  /// What went wrong with the last change, until the next one.
  package private(set) var problem: (display: UInt32, reason: Problem)?
  package var changed: () -> Void = {}
  private let trials: any Trials
  private let later: any Later
  private var running: (any RunningTrial)?
  private var isDecided = false
  private var number = 0
  /// The one that the question is about.
  package private(set) var display: UInt32 = 0

  package init(trials: any Trials, later: any Later) {
    self.trials = trials
    self.later = later
  }

  package func show(_ mode: Mode, on display: Display) {
    if mode != display.list.current { show([Change(display: display.id, mode: mode)]) }
  }

  /// Nobody is asked about a change that leaves every mode as it is: what could be seen before can be seen after it.
  package func show(_ changes: [Change]) {
    guard state == .idle, let first = changes.first else { return }
    let asks = changes.contains { $0.mode != nil }
    let wish = Wish(changes, seconds: asks ? Self.secondsToAnswer : nil)
    problem = nil
    display = changes.first { $0.mode != nil }?.display ?? first.display
    isDecided = false
    number += 1
    state = .starting(wish)
    running = trials.start(wish) { [weak self, number] news in
      if let self, number == self.number { hear(news, wish) }
    }
    if running == nil { return end(.died) }
    later.after(.seconds(wish.seconds ?? 0) + Self.patience) { [weak self, number] in
      // The process has its own clock. This is for the one that is frozen, and ends its change with it.
      if let self, number == self.number { running?.kill() }
    }
  }

  package func answer(_ answer: TrialAnswer) {
    guard case .asking(let wish) = state else { return }
    state = .ending(wish)
    running?.answer(answer)
  }

  private func hear(_ news: TrialNews?, _ wish: Wish) {
    switch news {
    case .on: if state == .starting(wish) { state = .asking(wish) }
    case .kept, .back: isDecided = true
    case .refused, .stuck:
      isDecided = true
      problem = (display, news == .refused ? .refused : .stuck)
    case nil: end(isDecided ? nil : .died)
    }
  }

  private func end(_ reason: Problem?) {
    guard state != .idle else { return }
    if let reason { problem = (display, reason) }
    running = nil
    state = .idle
  }
}
