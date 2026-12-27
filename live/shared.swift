import CoreGraphics

enum DisplayText {
  static func text(_ mode: CGDisplayMode) -> String {
    "\(mode.width) \(mode.height) \(mode.pixelWidth) \(mode.pixelHeight) \(mode.refreshRate)"
  }
}
