import AppKit
import GlowknobCore
import GlowknobInterface
import GlowknobSystem

@MainActor
final class ApplicationDelegate: NSObject, NSApplicationDelegate {
  private let application = Application(
    Host(
      displays: SystemDisplays(),
      trials: SystemTrials(program: Bundle.main.executableURL ?? Bundle.main.bundleURL),
      surface: SystemSurface(), wires: SystemWires(), light: SystemOwnLight(),
      around: SystemSurroundings(), hotKeys: CarbonHotKeys(), keyboard: SystemKeyboardKeys(),
      login: SystemLoginItem(), defaults: UserDefaults.standard,
      character: { KeyboardMap.current.character(for: $0) }))
  private var statusItem: NSStatusItem?
  private var waking: Task<Void, Never>?

  func applicationDidFinishLaunching(_ notification: Notification) {
    endOtherCopies()
    NSApp.mainMenu = WindowMenus.make()
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = Mark.image
    item.menu = application.menu.menu
    statusItem = item
    application.start()
    watchWake()
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    statusItem?.button?.performClick(nil)
    return false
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
