/// A display that is connected.
package struct Display: Sendable, Equatable, Identifiable {
  /// The number macOS gives it until it is disconnected.
  package let id: UInt32
  /// Stays the same when the display is connected again.
  package let key: String
  package let name: String
  package let list: ModeList
  package let place: Place
  /// It shows the picture of another display.
  package let isMirror: Bool

  package init(
    id: UInt32, key: String, name: String, list: ModeList, place: Place = Place(x: 0, y: 0),
    isMirror: Bool = false
  ) {
    self.id = id
    self.key = key
    self.name = name.shown
    self.list = list
    self.place = place
    self.isMirror = isMirror
  }

  /// Displays of the same name get a number, in their order.
  package static func numbered(_ displays: [Display]) -> [Display] {
    displays.enumerated().map { place, display in
      guard displays.filter({ $0.name == display.name }).count > 1 else { return display }
      let number = displays[...place].count { $0.name == display.name }
      return Display(
        id: display.id, key: display.key, name: "\(display.name) \(number)", list: display.list,
        place: display.place, isMirror: display.isMirror)
    }
  }
}

extension String {
  private static let longest = 48

  /// A display chooses its own name, so what would change the line around it is taken out.
  package var shown: String {
    let kept = unicodeScalars.filter {
      if $0.properties.isWhitespace { return true }
      return switch $0.properties.generalCategory {
      case .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .surrogate,
        .unassigned:
        false
      default: true
      }
    }
    let text = String(String.UnicodeScalarView(kept)).split(whereSeparator: \.isWhitespace)
      .joined(separator: " ")
    if text.isEmpty { return "Display" }
    return text.count > Self.longest ? "\(text.prefix(Self.longest - 1))…" : text
  }
}
