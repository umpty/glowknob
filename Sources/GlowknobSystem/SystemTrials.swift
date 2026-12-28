package import Foundation
package import GlowknobCore
import OSLog

/// Starts this program once more to show a mode, so that macOS takes the mode back when either of the two is gone.
@MainActor
package final class SystemTrials: Trials {
  private let program: URL

  package init(program: URL) {
    self.program = program
    // A process that is gone is found out by the write that fails.
    signal(SIGPIPE, SIG_IGN)
  }

  private final class Running: RunningTrial {
    let process = Process()
    let words = Pipe()
    let news = Pipe()

    func answer(_ answer: TrialAnswer) {
      let writing = words.fileHandleForWriting
      // Without an answer the end of the pipe says the same as goBack.
      if answer == .keep { try? writing.write(contentsOf: Data("keep\n".utf8)) }
      try? writing.close()
    }

    func kill() { if process.isRunning { Darwin.kill(process.processIdentifier, SIGKILL) } }
  }

  package func start(_ wish: Wish, heard: @escaping @MainActor (TrialNews?) -> Void)
    -> (any RunningTrial)?
  {
    let running = Running()
    running.process.executableURL = program
    running.process.standardInput = running.words
    running.process.standardOutput = running.news
    do {
      running.process.arguments = try wish.words
      try running.process.run()
    } catch {
      Logger().error("no trial: \(error)")
      return nil
    }
    Task {
      // It keeps `running` until the end, and with it the pipe whose end would put the mode back.
      do {
        for try await line in running.news.fileHandleForReading.bytes.lines {
          if let news = TrialNews(rawValue: line) { heard(news) }
        }
      } catch {
        Logger().error("no news from the trial: \(error)")
      }
      withExtendedLifetime(running) { heard(nil) }
    }
    return running
  }
}
