import AppKit
import GlowknobInterface
import GlowknobSystem

@MainActor
final class ApplicationDelegate: NSObject, NSApplicationDelegate {
  private let application = Application(
    Host(
      displays: SystemDisplays(),
      trials: SystemTrials(program: Bundle.main.executableURL ?? Bundle.main.bundleURL),
      present: { $0.present(on: $1) }))
  private var statusItem: NSStatusItem?

  func applicationDidFinishLaunching(_ notification: Notification) {
    endOtherCopies()
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = Mark.image
    item.menu = application.menu.menu
    statusItem = item
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    statusItem?.button?.performClick(nil)
    return false
  }

  /// The copy that was opened last stays, so that a new version takes over from the old one.
  private func endOtherCopies() {
    let copies = NSRunningApplication.runningApplications(
      withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
    for copy in copies where copy.processIdentifier != getpid() { copy.terminate() }
  }
}
