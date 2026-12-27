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
}

@MainActor
package protocol Trials: AnyObject {
  /// Calls `heard` for each word of the process, and with nothing when it has ended. Nothing when it cannot start.
  func start(_ wish: ModeWish, heard: @escaping @MainActor (TrialNews?) -> Void)
    -> (any RunningTrial)?
}

/// Changes a mode in three steps: it is shown, somebody says that it can be seen, and only then it is kept.
@MainActor
package final class Switcher {
  package enum State: Equatable {
    case idle
    case starting(ModeWish)
    /// The mode is on the display and waits for an answer.
    case asking(ModeWish)
    case ending(ModeWish)
  }

  package enum Problem: Equatable {
    case refused
    case stuck
    case died
  }

  package static let secondsToAnswer = 15

  package private(set) var state = State.idle { didSet { if state != oldValue { changed() } } }
  /// What went wrong with the last change, until the next one.
  package private(set) var problem: (display: UInt32, reason: Problem)?
  package var changed: () -> Void = {}
  private let trials: any Trials
  private var running: (any RunningTrial)?
  private var isDecided = false
  private var number = 0

  package init(trials: any Trials) { self.trials = trials }

  package func show(_ mode: Mode, on display: Display) {
    guard state == .idle, mode != display.list.current else { return }
    let wish = ModeWish(display: display.id, mode: mode, seconds: Self.secondsToAnswer)
    problem = nil
    isDecided = false
    number += 1
    state = .starting(wish)
    running = trials.start(wish) { [weak self, number] news in
      if let self, number == self.number { hear(news, wish) }
    }
    if running == nil { end(wish, .died) }
  }

  package func answer(_ answer: TrialAnswer) {
    guard case .asking(let wish) = state else { return }
    state = .ending(wish)
    running?.answer(answer)
  }

  private func hear(_ news: TrialNews?, _ wish: ModeWish) {
    switch news {
    case .on: if state == .starting(wish) { state = .asking(wish) }
    case .kept, .back: isDecided = true
    case .refused, .stuck:
      isDecided = true
      problem = (wish.display, news == .refused ? .refused : .stuck)
    case nil: end(wish, isDecided ? nil : .died)
    }
  }

  private func end(_ wish: ModeWish, _ reason: Problem?) {
    guard state != .idle else { return }
    if let reason { problem = (wish.display, reason) }
    running = nil
    state = .idle
  }
}
