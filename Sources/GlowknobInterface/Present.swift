package import AppKit

extension NSScreen {
  package var number: UInt32? {
    (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
  }
}

extension NSView {
  /// The window that holds this view.
  var host: NSWindow? {
    // SAFETY: AppKit clears the property before the window goes away, and all of this happens on the main thread.
    unsafe window
  }
}

extension NSWindow {
  private static let mostAttempts = 20
  private static let attemptInterval = Duration.milliseconds(50)

  /// Shows the window in the middle of the display, or of the one in use, in front and with the keyboard.
  package func present(on display: UInt32?) {
    let screen = NSScreen.screens.first { $0.number == display } ?? NSScreen.main
    if display != nil || !isVisible, let area = screen?.visibleFrame {
      if display == nil, let size = contentViewController?.view.fittingSize { setContentSize(size) }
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
