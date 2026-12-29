/// Finds the cable to a display.
@MainActor
package protocol Wires: AnyObject {
  /// Nothing when there is none, or when it is not certain which display it leads to.
  func wire(to display: UInt32) -> (any Wire)?
}

/// Displays whose light macOS controls itself: the one of a MacBook, and those of Apple.
@MainActor
package protocol OwnLight: AnyObject {
  /// From 0 to 1, or nothing when macOS does not control it.
  func level(of display: UInt32) -> Double?
  func set(_ level: Double, on display: UInt32) -> Bool
}

/// What the displays themselves can change, and what they said last.
@MainActor
package final class Controls {
  /// Some displays write every value into memory that wears out, so a drag sends few.
  package static let interval = Duration.milliseconds(200)

  private final class Line {
    let conversation: Conversation
    var readings: [Feature: Reading] = [:]
    var missing: Set<Feature> = []
    var isAsking = false
    var wasAsked = false
    var waiting: [@MainActor () -> Void] = []
    /// What still has to be sent. Only the last value of a drag counts.
    var wanted: [Feature: UInt16] = [:]
    /// What the display last said or was told successfully.
    var confirmed: [Feature: UInt16] = [:]
    var isSending = false

    init(_ conversation: Conversation) { self.conversation = conversation }
  }

  package var changed: (UInt32) -> Void = { _ in }
  private let wires: any Wires
  private let light: any OwnLight
  private let pause: @Sendable (Duration) async -> Void
  private var lines: [UInt32: Line] = [:]
  /// The displays whose light or contrast this program changed.
  private var touched: Set<UInt32> = []
  private var tasks: [Task<Void, Never>] = []

  package init(
    wires: any Wires, light: any OwnLight,
    pause: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
  ) {
    self.wires = wires
    self.light = light
    self.pause = pause
  }

  package func share(_ feature: Feature, of display: UInt32) -> Double? {
    if feature == .brightness, let level = light.level(of: display) {
      return Self.slider(level, floor: feature.floor)
    }
    return lines[display]?.readings[feature].map {
      Self.slider($0.share, floor: $0.floorShare(feature))
    }
  }

  /// The share of the range as the slider shows it, without the part below the floor.
  private static func slider(_ share: Double, floor: Double) -> Double {
    min(1, max(0, (share - floor) / (1 - floor)))
  }

  /// Where a key that changes the share by this much leads.
  package func share(_ feature: Feature, of display: UInt32, changedBy change: Double) -> Double? {
    if feature == .brightness, let level = light.level(of: display) {
      return min(1, max(0, Self.slider(level, floor: feature.floor) + change))
    }
    return lines[display]?.readings[feature].map {
      let floor = $0.floorShare(feature)
      return Self.slider($0.share(changedBy: change * (1 - floor)), floor: floor)
    }
  }

  /// What the display itself said last, without the floor taken off.
  package func reading(_ feature: Feature, of display: UInt32) -> Reading? {
    lines[display]?.readings[feature]
  }

  /// Whether there is a cable to the display and nothing it said could be understood.
  package func isSilent(_ display: UInt32) -> Bool {
    guard let line = lines[display] else { return false }
    return line.readings.isEmpty && line.missing.isEmpty
  }

  package func value(_ feature: Feature, of display: UInt32) -> UInt16? {
    lines[display]?.readings[feature]?.value
  }

  /// Asks the display again, because it has buttons of its own. Nothing is sent before somebody looks: displays that
  /// are asked while they wake up are known to fail.
  package func ask(_ display: UInt32) {
    guard light.level(of: display) == nil, let line = line(to: display), !line.isAsking,
      !line.isSending
    else { return }
    line.isAsking = true
    run {
      for feature in Feature.allCases where !line.missing.contains(feature) {
        let reply = await line.conversation.ask(feature)
        guard self.lines[display] === line else { return }
        switch reply {
        case .reading(let reading)
        where feature == .input || (reading.most > 0 && reading.value <= reading.most):
          if line.wanted[feature] == nil {
            line.readings[feature] = reading
            line.confirmed[feature] = reading.value
          }
        case .reading, .unsupported: line.missing.insert(feature)
        case .silent: break
        }
      }
      line.isAsking = false
      line.wasAsked = true
      self.changed(display)
      let waiting = line.waiting
      line.waiting = []
      for action in waiting { action() }
    }
  }

  /// Runs `action` at once, or after the display was asked for the first time.
  package func whenKnown(_ display: UInt32, _ action: @escaping @MainActor () -> Void) {
    guard light.level(of: display) == nil, let line = line(to: display), !line.wasAsked else {
      return action()
    }
    line.waiting.append(action)
    ask(display)
  }

  package func set(_ feature: Feature, to share: Double, on display: UInt32) {
    guard share.isFinite else { return }
    let share = min(1, max(0, share))
    if feature == .brightness, light.level(of: display) != nil {
      touched.insert(display)
      _ = light.set(feature.floor + (1 - feature.floor) * share, on: display)
      return
    }
    guard let reading = lines[display]?.readings[feature] else { return }
    let floor = reading.floorShare(feature)
    set(feature, toValue: reading.value(at: floor + (1 - floor) * share), on: display)
  }

  package func set(_ feature: Feature, toValue value: UInt16, on display: UInt32) {
    guard let line = lines[display], let old = line.readings[feature] else { return }
    let value = feature == .input ? value : min(old.most, max(value, old.floorValue(feature)))
    guard old.value != value else { return }
    if feature.floor > 0 { touched.insert(display) }
    line.readings[feature]?.value = value
    line.wanted[feature] = value
    guard !line.isSending else { return }
    line.isSending = true
    run {
      while let (feature, value) = line.wanted.first {
        line.wanted[feature] = nil
        if await line.conversation.change(feature, to: value) {
          line.confirmed[feature] = value
        } else {
          await self.show(what: feature, on: display, in: line)
        }
        await self.pause(Self.interval)
      }
      line.isSending = false
    }
  }

  /// A value that did not get there is not shown: what the display says now is, or else what it had before.
  private func show(what feature: Feature, on display: UInt32, in line: Line) async {
    let reply = await line.conversation.ask(feature)
    guard lines[display] === line, line.wanted[feature] == nil else { return }
    if case .reading(let reading) = reply, reading.most > 0, reading.value <= reading.most {
      line.readings[feature] = reading
      line.confirmed[feature] = reading.value
    } else if let value = line.confirmed[feature] {
      line.readings[feature]?.value = value
    }
    changed(display)
  }

  /// The darkest that glowknob leaves a display at when it ends: a picture that can hardly be seen is a way into
  /// trouble, and what somebody chose above it is theirs.
  package static let leastAtEnd = 0.15

  /// Raises what this program lowered to where it can still be seen, and leaves everything else as it is.
  package func putBack() async {
    await settle()
    for display in touched { ask(display) }
    await settle()
    for display in touched {
      if let level = light.level(of: display), level < Self.leastAtEnd {
        _ = light.set(Self.leastAtEnd, on: display)
      }
      for feature in [Feature.brightness, .contrast] {
        lift(feature, of: display, to: Self.leastAtEnd)
      }
    }
    await settle()
  }

  /// Reads again what the display says, so that what is shown was not only sent.
  package func reread(_ display: UInt32) async {
    await settle()
    lines[display]?.readings[.brightness] = nil
    lines[display]?.readings[.contrast] = nil
    ask(display)
    await settle()
  }

  /// Brings what the display said it has up to this share of its range, and leaves it when it is higher.
  package func lift(_ feature: Feature, of display: UInt32, to share: Double) {
    guard let reading = lines[display]?.readings[feature], reading.share < share else { return }
    set(feature, toValue: reading.value(at: share), on: display)
  }

  /// The cables are looked for again, because macOS may have moved a display to another one.
  package func forgetAll() { lines = [:] }

  package func forget(allBut displays: Set<UInt32>) {
    lines = lines.filter { displays.contains($0.key) }
  }

  /// Waits until everything that was begun is done.
  package func settle() async {
    while !tasks.isEmpty {
      let now = tasks
      tasks = []
      for task in now { await task.value }
    }
  }

  private func run(_ work: @escaping @MainActor () async -> Void) {
    tasks.removeAll { $0.isCancelled }
    tasks.append(Task { await work() })
  }

  private func line(to display: UInt32) -> Line? {
    if let line = lines[display] { return line }
    guard let wire = wires.wire(to: display) else { return nil }
    let line = Line(Conversation(wire, pause: pause))
    lines[display] = line
    return line
  }
}
