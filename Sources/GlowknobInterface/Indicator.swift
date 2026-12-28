package import AppKit
package import GlowknobCore

/// How far something is turned up.
private final class Bar: NSView {
  var level = 0.0 { didSet { needsDisplay = true } }

  override func draw(_ dirtyRect: NSRect) {
    for (share, color) in [(1, NSColor.quaternaryLabelColor), (level, .labelColor)] {
      let width = max(bounds.height, bounds.width * share)
      guard share > 0 else { continue }
      color.setFill()
      NSBezierPath(
        roundedRect: NSRect(x: 0, y: 0, width: width, height: bounds.height),
        xRadius: bounds.height / 2, yRadius: bounds.height / 2
      ).fill()
    }
  }
}

/// Shows what a key did, for a moment, at the bottom of the display that it belongs to.
@MainActor
package final class Indicator {
  private static let time = Duration.seconds(1)
  private static let edge = Theme.Space.wide * 4

  package let window: NSPanel
  private let bar = Bar()
  private let symbol = NSImageView()
  private var hiding: Task<Void, Never>?

  package init() {
    let area = NSRect(x: 0, y: 0, width: Theme.Size.indicatorWidth, height: Theme.Size.row)
    window = NSPanel(
      contentRect: area, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: true)
    window.isReleasedWhenClosed = false
    window.hidesOnDeactivate = false
    window.level = .statusBar
    window.ignoresMouseEvents = true
    window.isOpaque = false
    window.backgroundColor = .clear
    window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
    let ground = NSVisualEffectView(frame: area)
    ground.material = .hudWindow
    ground.state = .active
    ground.wantsLayer = true
    ground.layer?.cornerRadius = Theme.Radius.card
    for view in [symbol, bar] {
      view.translatesAutoresizingMaskIntoConstraints = false
      ground.addSubview(view)
    }
    window.contentView = ground
    NSLayoutConstraint.activate([
      symbol.leadingAnchor.constraint(equalTo: ground.leadingAnchor, constant: Theme.Space.large),
      symbol.widthAnchor.constraint(equalToConstant: Theme.Size.control),
      symbol.centerYAnchor.constraint(equalTo: ground.centerYAnchor),
      bar.leadingAnchor.constraint(equalTo: symbol.trailingAnchor, constant: Theme.Space.medium),
      bar.trailingAnchor.constraint(equalTo: ground.trailingAnchor, constant: -Theme.Space.large),
      bar.centerYAnchor.constraint(equalTo: ground.centerYAnchor),
      bar.heightAnchor.constraint(equalToConstant: Theme.Size.bar),
    ])
  }

  /// Puts it where it belongs without showing it.
  package func prepare(_ action: KeyAction, level: Double, in area: CGRect) {
    let isLight = action == .brighter || action == .darker
    symbol.image = NSImage(
      systemSymbolName: isLight ? "sun.max" : "speaker.wave.2",
      accessibilityDescription: isLight ? "Brightness" : "Volume")
    bar.level = level
    window.setFrameOrigin(
      CGPoint(x: area.midX - window.frame.width / 2, y: area.minY + Self.edge))
  }

  package func show() {
    window.orderFrontRegardless()
    hiding?.cancel()
    hiding = Task { [weak self] in
      try? await Task.sleep(for: Self.time)
      if !Task.isCancelled { self?.window.orderOut(nil) }
    }
  }
}
