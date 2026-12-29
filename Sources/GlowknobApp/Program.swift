import AppKit
import GlowknobCore
import GlowknobSystem

@main
enum Program {
  static let version = "0.1.1"

  private enum Status: Int32 {
    case success = 0
    case failure = 1
    case wrongUsage = 2
  }

  private static let usage = """
    usage: glowknob [--help | --version | --reset]

    Opened without a word it is the application in the menu bar.
    --reset kills glowknob, forgets how dark the displays were, and brings their light and contrast up to half at least, which it reads back.
    Quitting leaves every brightness as it was, except one below 15 percent, which becomes 15.
    Exit codes: 0 done, 1 failed, 2 wrong usage.
    """

  @MainActor
  static func main() {
    let words = Array(CommandLine.arguments.dropFirst())
    switch words.first {
    case nil: start()
    case Wish.word: tryChange(words)
    case "--reset" where words.count == 1: reset()
    case "--version" where words.count == 1: end(version, .success)
    case "--help" where words.count == 1, "-h" where words.count == 1: end(usage, .success)
    default: end(usage, .wrongUsage)
    }
  }

  /// A process of its own shows the change, see `Trial`.
  private static func tryChange(_ words: [String]) {
    guard let wish = Wish(words: words) else {
      return end("glowknob: \(Wish.word) is not for people", .wrongUsage)
    }
    let news = Trial.run(wish, on: SystemTrialMachine())
    exit(news == .kept || news == .back ? Status.success.rawValue : Status.failure.rawValue)
  }

  /// For somebody who cannot see the screen, and types it blind. A copy that hangs cannot be asked to end, so it is
  /// killed, and this waits until it is really gone.
  @MainActor
  private static func reset() {
    let defaults = UserDefaults.standard
    let others = NSRunningApplication.runningApplications(
      withBundleIdentifier: Bundle.main.bundleIdentifier ?? ""
    ).map(\.processIdentifier).filter { $0 != getpid() }
    for other in others { kill(other, SIGKILL) }
    let end = ContinuousClock.now + .seconds(5)
    func isGone(_ process: pid_t) -> Bool { kill(process, 0) != 0 && errno == ESRCH }
    while !others.allSatisfy(isGone) && ContinuousClock.now < end {
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
    }
    let stuck = !others.allSatisfy(isGone)
    CGDisplayRestoreColorSyncSettings()
    Task {
      let failed = await Reset.run(
        controls: Controls(wires: SystemWires(), light: SystemOwnLight()), light: SystemOwnLight(),
        displays: SystemDisplays(), storage: defaults)
      defaults.synchronize()
      if stuck { warn("glowknob: a running glowknob did not end") }
      for display in failed {
        warn(
          "glowknob: \(display.name) is not up when read again: set its light and contrast with the buttons of the display itself"
        )
      }
      exit(stuck || !failed.isEmpty ? Status.failure.rawValue : Status.success.rawValue)
    }
    dispatchMain()
  }

  private static func warn(_ text: String) {
    try? FileHandle.standardError.write(contentsOf: Data("\(text)\n".utf8))
  }

  private static func end(_ text: String, _ status: Status) {
    let output: FileHandle = status == .success ? .standardOutput : .standardError
    do { try output.write(contentsOf: Data("\(text)\n".utf8)) } catch {
      exit(Status.failure.rawValue)
    }
    exit(status.rawValue)
  }

  @MainActor
  private static func start() {
    let delegate = ApplicationDelegate()
    let application = NSApplication.shared
    application.setActivationPolicy(.accessory)
    application.delegate = delegate
    delegate.endOnSignals()
    withExtendedLifetime(delegate) { application.run() }
  }
}
