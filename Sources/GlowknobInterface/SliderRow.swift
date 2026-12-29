import AppKit

/// Says that the keyboard chose it, which a slider in a menu does not show by itself.
@MainActor
private final class ChosenSlider: NSSlider {
  var chosen: (Bool) -> Void = { _ in }

  override func becomeFirstResponder() -> Bool {
    chosen(true)
    return super.becomeFirstResponder()
  }

  override func resignFirstResponder() -> Bool {
    chosen(false)
    return super.resignFirstResponder()
  }
}

/// A line of the menu with a symbol and a slider, as in Control Center.
@MainActor
final class SliderRow: NSView {
  private let slider: ChosenSlider
  /// Whether the keyboard has chosen this slider.
  private(set) var isChosen = false {
    didSet { if isChosen != oldValue { needsDisplay = true } }
  }
  private let changed: (Double) -> Void

  init(_ name: String, symbol: String, value: Double, changed: @escaping (Double) -> Void) {
    self.changed = changed
    slider = ChosenSlider(value: value, minValue: 0, maxValue: 1, target: nil, action: nil)
    super.init(
      frame: NSRect(x: 0, y: 0, width: Theme.Size.menuWidth, height: Theme.Size.sliderRow))
    autoresizingMask = .width
    slider.target = self
    slider.action = #selector(move)
    slider.isContinuous = true
    // The system draws the line of a slider grey when its window is not the one in use, and in a menu that depends
    // on the order in which the rows were drawn. Every slider looks the same at the same value.
    slider.trackFillColor = .controlAccentColor
    slider.chosen = { [weak self] in self?.setChosen($0) }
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

  func setChosen(_ isChosen: Bool) { self.isChosen = isChosen }

  override func viewWillMove(toWindow newWindow: NSWindow?) {
    if newWindow == nil { isChosen = false }
  }

  override func draw(_ dirtyRect: NSRect) {
    guard isChosen else { return }
    Theme.Color.chosen.setFill()
    NSBezierPath(
      roundedRect: bounds.insetBy(dx: Theme.Space.lit, dy: 1), xRadius: Theme.Radius.row,
      yRadius: Theme.Radius.row
    ).fill()
  }

  /// The menu hands its keys to the line that is chosen, so the arrows can move the slider.
  override var acceptsFirstResponder: Bool { true }

  override func becomeFirstResponder() -> Bool {
    isChosen = true
    return true
  }

  override func resignFirstResponder() -> Bool {
    isChosen = false
    return true
  }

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
