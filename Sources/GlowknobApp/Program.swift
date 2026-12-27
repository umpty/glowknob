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
    usage: glowknob [--help | --version]

    Opened without a word it is the application in the menu bar.
    Exit codes: 0 done, 1 failed, 2 wrong usage.
    """

  @MainActor
  static func main() {
    let words = Array(CommandLine.arguments.dropFirst())
    switch words.first {
    case nil: start()
    case ModeWish.word: tryMode(words)
    case "--version" where words.count == 1: end(version, .success)
    case "--help" where words.count == 1, "-h" where words.count == 1: end(usage, .success)
    default: end(usage, .wrongUsage)
    }
  }

  /// A process of its own shows the mode, see `Trial`.
  private static func tryMode(_ words: [String]) {
    guard let wish = ModeWish(words: words) else {
      return end("glowknob: \(ModeWish.word) is not for people", .wrongUsage)
    }
    let news = Trial.run(wish, on: SystemTrialMachine())
    exit(news == .kept || news == .back ? Status.success.rawValue : Status.failure.rawValue)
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
    withExtendedLifetime(delegate) { application.run() }
  }
}
