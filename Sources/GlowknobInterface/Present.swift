package import AppKit

extension NSWindow {
  private static let mostAttempts = 20
  private static let attemptInterval = Duration.milliseconds(50)

  /// Shows the window in the middle of the display, in front and with the keyboard.
  package func present(on display: UInt32) {
    let key = NSDeviceDescriptionKey("NSScreenNumber")
    let screen = NSScreen.screens.first {
      ($0.deviceDescription[key] as? NSNumber)?.uint32Value == display
    }
    if let area = (screen ?? NSScreen.main)?.visibleFrame {
      setFrameOrigin(CGPoint(x: area.midX - frame.width / 2, y: area.midY - frame.height / 2))
    }
    NSApp.activate()
    makeKeyAndOrderFront(nil)
    orderFrontRegardless()
    // The system may turn the request down while a menu closes.
    Task {
      for _ in 0..<Self.mostAttempts where isVisible && !NSApp.isActive {
        NSRunningApplication.current.activate(options: .activateAllWindows)
        try? await Task.sleep(for: Self.attemptInterval)
      }
      if isVisible, NSApp.isActive, NSApp.keyWindow == nil { makeKey() }
    }
  }
}
