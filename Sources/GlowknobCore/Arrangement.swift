import Foundation

/// How a set of displays was, by the keys that stay the same when they are connected again.
package struct Arrangement: Sendable, Equatable, Codable {
  package struct Part: Sendable, Equatable, Codable {
    let key: String
    let mode: Mode
    let x: Int
    let y: Int
  }

  package let parts: [Part]

  package init(_ displays: [Display]) {
    parts = displays.map { display in
      Part(key: display.key, mode: display.list.current, x: display.place.x, y: display.place.y)
    }
  }

  /// What is different now, and nothing when these are other displays, or when one of them mirrors another.
  package func changes(for displays: [Display]) -> [Change]? {
    guard !displays.contains(where: \.isMirror), Self.key(of: displays) == parts.map(\.key).sorted()
    else { return nil }
    var places: [Change] = []
    var isMoved = false
    for part in parts {
      guard let display = displays.first(where: { $0.key == part.key }) else { return nil }
      let place = Place(x: part.x, y: part.y)
      let hasMode = display.list.current.looksLike(part.mode)
      isMoved = isMoved || !hasMode || display.place != place
      places.append(Change(display: display.id, mode: hasMode ? nil : part.mode, place: place))
    }
    // Moving one display moves its neighbours, so all of them are named.
    return isMoved ? places : []
  }

  package static func key(of displays: [Display]) -> [String] { displays.map(\.key).sorted() }
}

/// The arrangements that somebody saved, one for each set of displays.
@MainActor
package final class Arrangements {
  private static let savedKey = "arrangements"
  private static let automaticKey = "putsBack"
  private static let most = 50
  /// macOS arranges displays itself when they are connected, and may take a few steps for it.
  package static let calm = Duration.seconds(3)

  private let displays: any Displays
  private let switcher: Switcher
  private let storage: any PreferencesStorage
  private let later: any Later
  private var saved: [Arrangement]
  private var last: [String] = []
  private var number = 0

  package init(
    displays: any Displays, switcher: Switcher, storage: any PreferencesStorage, later: any Later
  ) {
    self.displays = displays
    self.switcher = switcher
    self.storage = storage
    self.later = later
    let data = storage.object(forKey: Self.savedKey) as? Data
    saved = data.flatMap { try? JSONDecoder().decode([Arrangement].self, from: $0) } ?? []
    putsBack = storage.object(forKey: Self.automaticKey) as? Bool ?? false
    last = Arrangement.key(of: displays.all)
  }

  /// Whether a saved arrangement comes back by itself when its displays are connected.
  package var putsBack: Bool {
    didSet { storage.set(putsBack, forKey: Self.automaticKey) }
  }

  package var hasOne: Bool { changes != nil }

  /// What Put Back would do now.
  package var changes: [Change]? {
    let now = displays.all
    return saved.lazy.compactMap { $0.changes(for: now) }.first
  }

  package var canSave: Bool { !displays.all.contains(where: \.isMirror) }

  package func save() {
    let now = displays.all
    guard canSave else { return }
    let key = Arrangement.key(of: now)
    saved.removeAll { $0.parts.map(\.key).sorted() == key }
    saved.insert(Arrangement(now), at: 0)
    saved = Array(saved.prefix(Self.most))
    storage.set(try? JSONEncoder().encode(saved), forKey: Self.savedKey)
  }

  package func putBack() {
    if let changes, !changes.isEmpty { switcher.show(changes) }
  }

  /// Called after every change of the displays.
  package func settle() {
    let key = Arrangement.key(of: displays.all)
    guard key != last else { return }
    last = key
    number += 1
    guard putsBack else { return }
    later.after(Self.calm) { [weak self, number] in
      guard let self, number == self.number else { return }
      putBack()
    }
  }
}
