import AppKit

/// Every size and colour that is not one of the system. Nothing else holds a number that is seen.
enum Theme {
  enum Space {
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    /// The space around the lit line of a menu.
    static let lit: CGFloat = 5
    /// Where the text of a menu begins.
    static let menuEdge: CGFloat = 14
    static let large: CGFloat = 16
    static let wide: CGFloat = 24
  }

  enum Size {
    static let bar: CGFloat = 4
    static let symbol: CGFloat = 16
    static let control: CGFloat = 24
    static let sliderRow: CGFloat = 32
    static let row: CGFloat = 40
    static let rowWithNote: CGFloat = 52
    static let button: CGFloat = 88
    static let fieldWidth: CGFloat = 144
    static let indicatorWidth: CGFloat = 256
    static let menuWidth: CGFloat = 256
    static let question: CGFloat = 320
    static let settingsWidth: CGFloat = 480
  }

  enum Radius {
    static let card: CGFloat = 12
    /// The line that a menu lights up for the item that is chosen.
    static let row: CGFloat = 6
  }

  enum Text {
    static let body: CGFloat = 13
    static let note: CGFloat = 11
  }

  @MainActor
  enum Color {
    /// The ground of rows that belong together.
    static let plate = NSColor(name: nil) {
      NSColor(white: $0.isDark ? 1 : 0, alpha: $0.isDark ? 0.06 : 0.04)
    }
    /// The ground of the slider that the keyboard has chosen, as the menu lights up an item.
    static let chosen = NSColor(name: nil) {
      NSColor(white: $0.isDark ? 1 : 0, alpha: $0.isDark ? 0.14 : 0.1)
    }
    /// The red of the system is too light for small words.
    static let problem = NSColor(name: nil) {
      $0.isDark
        ? NSColor(srgbRed: 1, green: 0.5, blue: 0.47, alpha: 1)
        : NSColor(srgbRed: 0.76, green: 0.12, blue: 0.1, alpha: 1)
    }
  }
}

extension NSAppearance {
  var isDark: Bool { bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
}
