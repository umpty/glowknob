import AppKit
package import GlowknobCore
import GlowknobInterface

/// Hears a click, also one that comes from another program.
private final class ClickView: NSView {
  private let clicked: () -> Void

  init(clicked: @escaping () -> Void) {
    self.clicked = clicked
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { nil }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseUp(with event: NSEvent) { clicked() }
}

/// The curves of CoreGraphics, and a window that lets every click through.
@MainActor
package final class SystemSurface: Surface {
  package var clicked: (UInt32) -> Void = { _ in }
  private var covers: [UInt32: NSWindow] = [:]
  private var black: [UInt32: NSWindow] = [:]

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

  package func blacken(_ display: UInt32, _ isBlack: Bool) {
    guard isBlack, let screen = NSScreen.screens.first(where: { $0.number == display }) else {
      black.removeValue(forKey: display)?.close()
      return
    }
    let window = black[display] ?? Self.cover()
    black[display] = window
    window.ignoresMouseEvents = false
    window.contentView = ClickView { [weak self] in self?.clicked(display) }
    window.setFrame(screen.frame, display: true)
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
