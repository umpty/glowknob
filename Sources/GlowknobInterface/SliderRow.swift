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

  @objc private func move() { changed(slider.doubleValue) }
}
