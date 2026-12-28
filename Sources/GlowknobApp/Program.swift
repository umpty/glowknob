import AppKit
import GlowknobCore
import GlowknobSystem

@main
enum Program {
  static let version = "0.1.0"

  private enum Status: Int32 {
    case success = 0
    case failure = 1
    case wrongUsage = 2
  }

  private static let usage = """
    usage: glowknob [--help | --version | --reset]

    Opened without a word it is the application in the menu bar.
    --reset ends glowknob, forgets how dark the displays were, and brings their light up to half at least.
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

  /// For somebody who cannot see the screen, and types it blind.
  @MainActor
  private static func reset() {
    let defaults = UserDefaults.standard
    let others = NSRunningApplication.runningApplications(
      withBundleIdentifier: Bundle.main.bundleIdentifier ?? ""
    )
    .filter { $0.processIdentifier != getpid() }
    for other in others { other.terminate() }
    let end = ContinuousClock.now + .seconds(5)
    while others.contains(where: { !$0.isTerminated }) && ContinuousClock.now < end {
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
    }
    var stuck = false
    for other in others where !other.isTerminated {
      stuck = !other.forceTerminate() || stuck
    }
    CGDisplayRestoreColorSyncSettings()
    Task {
      await Reset.run(
        controls: Controls(wires: SystemWires(), light: SystemOwnLight()), light: SystemOwnLight(),
        displays: SystemDisplays(), storage: defaults)
      defaults.synchronize()
      exit(stuck ? Status.failure.rawValue : Status.success.rawValue)
    }
    dispatchMain()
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
