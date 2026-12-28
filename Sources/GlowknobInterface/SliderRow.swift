import AppKit

/// A line of the menu with a symbol and a slider, as in Control Center.
@MainActor
final class SliderRow: NSView {
  private let slider: NSSlider
  private let changed: (Double) -> Void

  init(_ name: String, symbol: String, value: Double, changed: @escaping (Double) -> Void) {
    self.changed = changed
    slider = NSSlider(value: value, minValue: 0, maxValue: 1, target: nil, action: nil)
    super.init(
      frame: NSRect(x: 0, y: 0, width: Theme.Size.menuWidth, height: Theme.Size.sliderRow))
    autoresizingMask = .width
    slider.target = self
    slider.action = #selector(move)
    slider.isContinuous = true
    slider.setAccessibilityLabel(name)
    let image = NSImageView(
      image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
    image.contentTintColor = .secondaryLabelColor
    image.setAccessibilityElement(false)
    for view in [image, slider] {
      view.translatesAutoresizingMaskIntoConstraints = false
      addSubview(view)
    }
    NSLayoutConstraint.activate([
      image.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Theme.Space.menuEdge),
      image.widthAnchor.constraint(equalToConstant: Theme.Size.symbol),
      image.centerYAnchor.constraint(equalTo: centerYAnchor),
      slider.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: Theme.Space.small),
      slider.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Theme.Space.menuEdge),
      slider.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { nil }

  /// Shows what the display says, unless somebody is moving the slider at this moment.
  func show(_ value: Double) {
    if NSEvent.pressedMouseButtons == 0 { slider.doubleValue = value }
  }

  /// The menu hands its keys to the line that is chosen, so the arrows can move the slider.
  override var acceptsFirstResponder: Bool { true }

  override func keyDown(with event: NSEvent) {
    switch event.keyCode {
    case 123, 125: step(-Self.step)
    case 124, 126: step(Self.step)
    default: super.keyDown(with: event)
    }
  }

  private static let step = 1.0 / 16

  private func step(_ change: Double) {
    slider.doubleValue = min(1, max(0, slider.doubleValue + change))
    move()
  }

  @objc private func move() { changed(slider.doubleValue) }
}
