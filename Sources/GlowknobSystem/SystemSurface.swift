import AppKit
package import GlowknobCore
import GlowknobInterface

/// The curves of CoreGraphics, and a window that lets every click through.
@MainActor
package final class SystemSurface: Surface {
  private var covers: [UInt32: NSWindow] = [:]

  package init() {}

  package func curves(of display: UInt32) -> Curves? {
    let most = CGDisplayGammaTableCapacity(display)
    guard most > 1 else { return nil }
    var (red, green, blue) = (
      [Float](repeating: 0, count: Int(most)), [Float](repeating: 0, count: Int(most)),
      [Float](repeating: 0, count: Int(most))
    )
    var count: UInt32 = 0
    // SAFETY: each list has room for as many numbers as the call is told.
    let status = unsafe CGGetDisplayTransferByTable(display, most, &red, &green, &blue, &count)
    guard status == .success, count > 1 else { return nil }
    let used = Int(count)
    return Curves(
      red: Array(red.prefix(used)), green: Array(green.prefix(used)), blue: Array(blue.prefix(used))
    )
  }

  package func set(_ curves: Curves, on display: UInt32) -> Bool {
    let count = min(curves.red.count, curves.green.count, curves.blue.count)
    // SAFETY: each list holds at least as many numbers as the call is told.
    return unsafe CGSetDisplayTransferByTable(
      display, UInt32(count), curves.red, curves.green, curves.blue) == .success
  }

  package func cover(_ display: UInt32, opacity: Double) {
    guard opacity > 0, let screen = NSScreen.screens.first(where: { $0.number == display }) else {
      covers.removeValue(forKey: display)?.close()
      return
    }
    let window = covers[display] ?? Self.cover()
    covers[display] = window
    window.setFrame(screen.frame, display: true)
    window.alphaValue = opacity
    window.orderFrontRegardless()
  }

  private static func cover() -> NSWindow {
    let window = NSWindow(
      contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.backgroundColor = .black
    window.ignoresMouseEvents = true
    window.hasShadow = false
    window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
    window.collectionBehavior = [
      .canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary,
    ]
    window.setAccessibilityElement(false)
    return window
  }
}
