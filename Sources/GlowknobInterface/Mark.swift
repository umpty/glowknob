package import AppKit

/// The face of the mark in the menu bar: two eyes, and a slider as its mouth.
package enum Mark {
  private static let size = CGSize(width: 20, height: 16)
  private static let eyes = [CGPoint(x: 5, y: 4.5), CGPoint(x: 15, y: 4.5)]
  private static let eye: CGFloat = 2.25
  private static let track = CGRect(x: 2, y: 11, width: 16, height: 1.5)
  private static let knob = CGPoint(x: 13, y: 11.75)
  private static let knobRadius: CGFloat = 2.75

  package static var image: NSImage {
    let image = NSImage(size: size, flipped: true) { _ in
      NSColor.black.setFill()
      for eye in eyes { circle(eye, Self.eye).fill() }
      NSBezierPath(roundedRect: track, xRadius: track.height / 2, yRadius: track.height / 2).fill()
      circle(knob, knobRadius).fill()
      return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "glowknob"
    return image
  }

  private static func circle(_ middle: CGPoint, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(
      ovalIn: CGRect(
        x: middle.x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius))
  }
}
