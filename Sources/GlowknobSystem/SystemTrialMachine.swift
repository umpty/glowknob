import CoreGraphics
import Foundation
package import GlowknobCore

/// The side of the process that shows a change. It is the only code that changes a mode or a place.
package struct SystemTrialMachine: TrialMachine {
  private static let patience = Duration.seconds(5)
  private static let interval: useconds_t = 50_000
  private static let longestAnswer = 64

  private let input: Int32

  /// `input` is where the answer comes from.
  package init(input: Int32 = STDIN_FILENO) { self.input = input }

  package func modes(of display: UInt32) -> [Mode] {
    DisplayModes.all(of: display).map(DisplayModes.mode)
  }

  package func current() -> [Change] {
    DisplayModes.connected.compactMap { display in
      DisplayModes.current(of: display).map {
        Change(display: display, mode: $0, place: DisplayModes.place(of: display))
      }
    }
  }

  package func set(_ changes: [Change], lasting: Bool) -> Bool {
    var transaction: CGDisplayConfigRef?
    // SAFETY: it is made by the first call and freed by the last one, or by the one that cancels it.
    guard unsafe CGBeginDisplayConfiguration(&transaction) == .success,
      let transaction = unsafe transaction
    else { return false }
    for change in changes {
      guard unsafe add(change, to: transaction) else {
        unsafe CGCancelDisplayConfiguration(transaction)
        return false
      }
    }
    return unsafe CGCompleteDisplayConfiguration(transaction, lasting ? .permanently : .forAppOnly)
      == .success
  }

  @unsafe private func add(_ change: Change, to transaction: CGDisplayConfigRef) -> Bool {
    let display = change.display
    if let place = change.place {
      guard
        unsafe CGConfigureDisplayOrigin(transaction, display, Int32(place.x), Int32(place.y))
          == .success
      else { return false }
    }
    guard let mode = change.mode else { return true }
    let modes = DisplayModes.all(of: display)
    guard let wanted = modes.first(where: { $0.ioDisplayModeID == mode.id }) else { return false }
    return unsafe CGConfigureDisplayWithDisplayMode(transaction, display, wanted, nil) == .success
  }

  package func shows(_ changes: [Change]) -> Bool {
    let end = ContinuousClock.now + Self.patience
    while ContinuousClock.now < end {
      let now = current()
      if changes.allSatisfy({ change in now.contains { Self.isLike(change, $0) } }) { return true }
      usleep(Self.interval)
    }
    return false
  }

  private static func isLike(_ change: Change, _ now: Change) -> Bool {
    guard change.display == now.display else { return false }
    if let mode = change.mode, now.mode?.looksLike(mode) != true { return false }
    return change.place.map { $0 == now.place } ?? true
  }

  package func answer(within seconds: Int) -> TrialAnswer {
    let end = ContinuousClock.now + .seconds(seconds)
    var heard: [UInt8] = []
    while heard.count < Self.longestAnswer {
      let left = (end - ContinuousClock.now) / .milliseconds(1)
      guard left > 0 else { return .silence }
      var waiting = pollfd(fd: input, events: Int16(POLLIN), revents: 0)
      // SAFETY: one entry is handed over and counted as one.
      guard unsafe poll(&waiting, 1, Int32(left.rounded(.up))) != 0 else { continue }
      var byte: UInt8 = 0
      // SAFETY: there is room for the one byte that is asked for.
      guard unsafe read(input, &byte, 1) == 1 else { return .goBack }
      if byte == UInt8(ascii: "\n") { return heard == Array("keep".utf8) ? .keep : .goBack }
      heard.append(byte)
    }
    return .goBack
  }

  package func tell(_ news: TrialNews) {
    // Whoever is gone does not listen, and the end of the pipe says so.
    try? FileHandle.standardOutput.write(contentsOf: Data("\(news.rawValue)\n".utf8))
  }
}
