/// One of the places in the registry of macOS where a cable ends.
package struct CableEnd: Sendable, Equatable {
  package let path: String
  package let isExternal: Bool

  package init(path: String, isExternal: Bool) {
    self.path = path
    self.isExternal = isExternal
  }
}

package enum Cable {
  /// The end that belongs to the display at `location`. A command to the wrong display is worse than none, so nothing
  /// is guessed: the names have to match, or there may be only one display and one end.
  package static func end(
    for location: String, among ends: [CableEnd], externalDisplays: Int
  ) -> Int? {
    let external = ends.indices.filter { ends[$0].isExternal }
    let parts = location.split(separator: "/").map { $0.prefix { $0 != "@" } }
    guard let part = parts.last(where: { $0.hasPrefix("dispext") }) else { return nil }
    let matching = external.filter {
      ends[$0].path.split(separator: "/").contains { $0.hasPrefix("\(part):") }
    }
    if matching.count == 1 { return matching.first }
    let isNamed = external.contains { ends[$0].path.contains("/dispext") }
    return matching.isEmpty && !isNamed && external.count == 1 && externalDisplays == 1
      ? external.first : nil
  }
}
