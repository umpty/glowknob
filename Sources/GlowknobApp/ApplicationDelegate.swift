import AppKit
import GlowknobCore
import GlowknobInterface
import GlowknobSystem

private func startOfTheMac() -> Int {
  var time = timeval()
  var size = MemoryLayout<timeval>.size
  // SAFETY: the call writes one `timeval`, and `size` says how much room there is.
  guard unsafe sysctlbyname("kern.boottime", &time, &size, nil, 0) == 0 else { return 0 }
  return time.tv_sec
}

@MainActor
private func makeHost() -> GlowknobInterface.Host {
  var host = GlowknobInterface.Host(
    displays: SystemDisplays(),
    trials: SystemTrials(program: Bundle.main.executableURL ?? Bundle.main.bundleURL),
    surface: SystemSurface(), wires: SystemWires(), light: SystemOwnLight(),
    around: SystemSurroundings(), hotKeys: CarbonHotKeys(), keyboard: SystemKeyboardKeys(),
    login: SystemLoginItem(), defaults: UserDefaults.standard,
    character: { KeyboardMap.current.character(for: $0) }, safeStart: holdsShift())
  host.boot = startOfTheMac()
  host.process = getpid()
  host.isRunning = { kill($0, 0) == 0 }
  return host
}

private func holdsShift() -> Bool {
  CGEventSource.flagsState(.combinedSessionState).contains(.maskShift)
}

@MainActor
final class ApplicationDelegate: NSObject, NSApplicationDelegate {
  private let application = Application(makeHost())
  private var statusItem: NSStatusItem?
  private var waking: Task<Void, Never>?
  private var sessions: [Task<Void, Never>] = []
  private var signals: [any DispatchSourceSignal] = []

  func applicationDidFinishLaunching(_ notification: Notification) {
    endOtherCopies()
    NSApp.mainMenu = WindowMenus.make()
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = Mark.image
    item.menu = application.menu.menu
    statusItem = item
    application.start()
    watchWake()
    watchSession()
  }

  /// Without this a signal ends the process without the end that gives the displays back.
  func endOnSignals() {
    for number in [SIGTERM, SIGHUP, SIGINT] {
      signal(number, SIG_IGN)
      let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
      source.setEventHandler { NSApp.terminate(nil) }
      source.resume()
      signals.append(source)
    }
  }

  /// A program that keeps running behind another user would leave that user with a dark display.
  private func watchSession() {
    let center = NSWorkspace.shared.notificationCenter
    for (name, act) in [
      (NSWorkspace.sessionDidResignActiveNotification, { (a: Application) in a.suspend() }),
      (NSWorkspace.sessionDidBecomeActiveNotification, { (a: Application) in a.resume() }),
    ] {
      sessions.append(
        Task { [application] in
          for await _ in center.notifications(named: name).map({ _ in 0 }) { act(application) }
        })
    }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    statusItem?.button?.performClick(nil)
    return false
  }

  /// The light and the contrast that this program lowered go back first, as far as the displays answer in time. The
  /// run loop is turned by hand, because the answers of the displays come through it.
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    var isDone = false
    let controls = application.controls
    Task {
      await controls.putBack(below: Reset.least)
      isDone = true
    }
    let end = ContinuousClock.now + .seconds(4)
    while !isDone && ContinuousClock.now < end {
      RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.05))
    }
    return .terminateNow
  }

  func applicationWillTerminate(_ notification: Notification) { application.end() }

  /// Displays come back from sleep with the curves of their profile.
  private func watchWake() {
    let center = NSWorkspace.shared.notificationCenter
    waking = Task { [application] in
      for await _ in center.notifications(named: NSWorkspace.screensDidWakeNotification).map({ _ in
        0
      }) {
        application.lights.settle()
      }
    }
  }

  /// The copy that was opened last stays, so that a new version takes over from the old one.
  private func endOtherCopies() {
    let copies = NSRunningApplication.runningApplications(
      withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
    for copy in copies where copy.processIdentifier != getpid() { copy.terminate() }
  }
}
