/// The room that a mode gives, and whether it is drawn with more than one pixel for each point.
package struct Size: Sendable, Hashable, Comparable {
  package let width: Int
  package let height: Int
  package let isSharp: Bool

  package init(width: Int, height: Int, isSharp: Bool) {
    self.width = width
    self.height = height
    self.isSharp = isSharp
  }

  /// The one with less room comes first.
  package static func < (first: Size, second: Size) -> Bool {
    (first.width * first.height, first.width, first.isSharp ? 1 : 0)
      < (second.width * second.height, second.width, second.isSharp ? 1 : 0)
  }
}

/// One way in which macOS can drive a display.
package struct Mode: Sendable, Hashable, Codable {
  package let id: Int32
  package let width: Int
  package let height: Int
  package let pixelWidth: Int
  package let pixelHeight: Int
  /// In hertz. Zero when the display does not tell.
  package let refreshRate: Double
  /// The one that the display was made for.
  package let isNative: Bool
  /// macOS holds it fit for a desktop.
  package let isUsable: Bool

  package init(
    id: Int32, width: Int, height: Int, pixelWidth: Int, pixelHeight: Int, refreshRate: Double,
    isNative: Bool = false, isUsable: Bool = true
  ) {
    self.id = id
    self.width = width
    self.height = height
    self.pixelWidth = pixelWidth
    self.pixelHeight = pixelHeight
    self.refreshRate = refreshRate
    self.isNative = isNative
    self.isUsable = isUsable
  }

  package var size: Size { Size(width: width, height: height, isSharp: pixelWidth > width) }

  /// Whether nobody could tell the two apart. The number of a mode changes when a display is connected again.
  package func looksLike(_ other: Mode) -> Bool {
    size == other.size && pixelWidth == other.pixelWidth && pixelHeight == other.pixelHeight
      && hasRate(of: other)
  }

  private static let sameRate = 0.005

  func hasRate(of other: Mode) -> Bool { abs(refreshRate - other.refreshRate) < Self.sameRate }
}

/// The modes of one display as somebody chooses from them: a size first, then a refresh rate.
package struct ModeList: Sendable, Equatable {
  package let modes: [Mode]
  package let current: Mode

  package init(_ modes: [Mode], current: Mode) {
    self.current = current
    self.modes = modes.filter { $0.isUsable || $0.id == current.id }
  }

  /// Every size once, the one with the most room first.
  package var sizes: [Size] { Set(modes.map(\.size)).sorted(by: >) }

  package var nativeSizes: Set<Size> { Set(modes.filter(\.isNative).map(\.size)) }

  /// The modes of the size in use, one for each refresh rate, the fastest first.
  package var rates: [Mode] { rates(of: current.size) }

  /// The mode of this size that changes the refresh rate the least: the same one, or else the next slower one.
  package func mode(for size: Size) -> Mode? {
    if size == current.size { return current }
    let rates = rates(of: size)
    return rates.first { $0.hasRate(of: current) || $0.refreshRate < current.refreshRate }
      ?? rates.last
  }

  /// macOS lists some modes twice. The one in use stands for its twins, then the one of the display itself.
  private func rates(of size: Size) -> [Mode] {
    var result: [Mode] = []
    let ordered = modes.filter { $0.size == size }.sorted { rank($0) < rank($1) }
    for mode in ordered where !result.contains(where: { $0.hasRate(of: mode) }) {
      result.append(mode)
    }
    return result.sorted { $0.refreshRate > $1.refreshRate }
  }

  private func rank(_ mode: Mode) -> (Int, Int, Int32) {
    (mode.id == current.id ? 0 : 1, mode.isNative ? 0 : 1, mode.id)
  }
}
