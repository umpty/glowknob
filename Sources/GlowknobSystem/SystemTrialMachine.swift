import CoreGraphics
import Foundation
package import GlowknobCore

/// The side of the process that shows the mode. It is the only code that changes one.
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

  package func current(of display: UInt32) -> Mode? { DisplayModes.current(of: display) }

  package func set(_ mode: Mode, on display: UInt32, lasting: Bool) -> Bool {
    let modes = DisplayModes.all(of: display)
    guard let wanted = modes.first(where: { DisplayModes.mode($0).id == mode.id }) else {
      return false
    }
    var change: CGDisplayConfigRef?
    // SAFETY: the change is made by the first call and freed by the last one, or by the one that cancels it.
    guard unsafe CGBeginDisplayConfiguration(&change) == .success, let change = unsafe change else {
      return false
    }
    guard unsafe CGConfigureDisplayWithDisplayMode(change, display, wanted, nil) == .success else {
      unsafe CGCancelDisplayConfiguration(change)
      return false
    }
    return unsafe CGCompleteDisplayConfiguration(change, lasting ? .permanently : .forAppOnly)
      == .success
  }

  package func shows(_ mode: Mode, on display: UInt32) -> Bool {
    let end = ContinuousClock.now + Self.patience
    while ContinuousClock.now < end {
      if current(of: display)?.looksLike(mode) == true { return true }
      usleep(Self.interval)
    }
    return false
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
