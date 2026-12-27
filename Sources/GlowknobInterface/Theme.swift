import CoreGraphics

/// Every size that is not one of the system. Nothing else holds a number that is seen.
enum Theme {
  enum Space {
    static let small: CGFloat = 8
    static let large: CGFloat = 16
    static let wide: CGFloat = 24
  }

  enum Size {
    static let question: CGFloat = 320
    static let button: CGFloat = 88
  }

  enum Text {
    static let body: CGFloat = 13
  }
}
