import AppKit
import GlowknobCore
import GlowknobInterface
import Synchronization

func mode(
  _ id: Int32, _ width: Int, _ height: Int, sharp: Bool = false, at rate: Double = 60,
  native: Bool = false, usable: Bool = true
) -> Mode {
  let scale = sharp ? 2 : 1
  return Mode(
    id: id, width: width, height: height, pixelWidth: width * scale, pixelHeight: height * scale,
    refreshRate: rate, isNative: native, isUsable: usable)
}

/// The modes of a display of 2560 by 1440 pixels.
enum Desk {
  static let plain = mode(1, 2560, 1440, native: true)
  static let fast = mode(2, 2560, 1440, at: 144, native: true)
  static let film = mode(3, 2560, 1440, at: 59.94)
  static let sharp = mode(4, 2560, 1440, sharp: true)
  static let large = mode(5, 1280, 720, sharp: true, at: 144)
  static let largeSlow = mode(6, 1280, 720, sharp: true)
  static let twin = mode(7, 2560, 1440)
  static let unfit = mode(8, 640, 480, usable: false)
  static let modes = [plain, fast, film, sharp, large, largeSlow, twin, unfit]
}

func display(
  _ id: UInt32 = 1, _ name: String = "Desk", current: Mode = Desk.plain,
  at place: Place = Place(x: 0, y: 0)
) -> Display {
  Display(
    id: id, key: "key \(id)", name: name, list: ModeList(Desk.modes, current: current), place: place
  )
}

@MainActor
final class FakeDisplays: Displays {
  var changed: () -> Void = {}
  var all: [Display]
  init(_ all: [Display]) { self.all = all }
}

@MainActor
final class FakeTrials: Trials {
  final class Running: RunningTrial {
    private(set) var answers: [TrialAnswer] = []
    private(set) var isKilled = false
    func answer(_ answer: TrialAnswer) { answers.append(answer) }
    func kill() { isKilled = true }
  }

  var starts = true
  private(set) var wishes: [Wish] = []
  private(set) var running: [Running] = []
  private(set) var hear: [@MainActor (TrialNews?) -> Void] = []

  func start(_ wish: Wish, heard: @escaping @MainActor (TrialNews?) -> Void)
    -> (any RunningTrial)?
  {
    guard starts else { return nil }
    wishes.append(wish)
    running.append(Running())
    hear.append(heard)
    return running.last
  }
}

/// Displays that do what macOS would do, or what it should not do.
final class FakeMachine: TrialMachine {
  enum Fault { case refuses, ignores, choosesAnother, losesItWhenKept, neverGoesBack }

  var fault: Fault?
  var answer = TrialAnswer.silence
  /// Pulled out while the question is open.
  var pulled: UInt32?
  private(set) var shown: [UInt32: Change]
  private(set) var lasting: [UInt32: Change]
  private(set) var told: [TrialNews] = []
  private(set) var seconds: Int?
  /// What was on the displays while the question was open.
  private(set) var asked: [UInt32: Change]?
  private(set) var sets: [Bool] = []
  /// How often it waited in vain, which takes seconds on a real display.
  private(set) var waits = 0

  init(_ displays: [UInt32] = [1]) {
    let all = displays.enumerated().map { number, id in
      (id, Change(display: id, mode: Desk.plain, place: Place(x: number * 2560, y: 0)))
    }
    shown = Dictionary(uniqueKeysWithValues: all)
    lasting = shown
  }

  func modes(of display: UInt32) -> [Mode] { shown[display] == nil ? [] : Desk.modes }
  func current() -> [Change] { shown.values.sorted { $0.display < $1.display } }

  private func apply(_ changes: [Change], to all: inout [UInt32: Change]) {
    for change in changes {
      all[change.display] = Change(
        display: change.display, mode: change.mode ?? all[change.display]?.mode,
        place: change.place ?? all[change.display]?.place)
    }
  }

  func set(_ changes: [Change], lasting: Bool) -> Bool {
    sets.append(lasting)
    let isBack = changes.allSatisfy { $0 == self.lasting[$0.display] }
    if fault == .refuses, !isBack { return false }
    if fault == .neverGoesBack, isBack { return true }
    if fault == .ignores { return true }
    let isOther = fault == .choosesAnother && !isBack || fault == .losesItWhenKept && lasting
    let real = isOther ? changes.map { Change(display: $0.display, mode: Desk.film) } : changes
    apply(real, to: &shown)
    if lasting, !isOther { apply(changes, to: &self.lasting) }
    return true
  }

  func shows(_ changes: [Change]) -> Bool {
    waits += changes.areMet(by: current()) ? 0 : 1
    return changes.areMet(by: current())
  }

  func answer(within seconds: Int) -> TrialAnswer {
    self.seconds = seconds
    asked = shown
    if let pulled { shown[pulled] = nil }
    return answer
  }

  func tell(_ news: TrialNews) { told.append(news) }
}

@MainActor
final class FakeStorage: PreferencesStorage {
  var values: [String: Any] = [:]
  func object(forKey key: String) -> Any? { values[key] }
  func set(_ value: Any?, forKey key: String) { values[key] = value }
}

/// Goes on when it is told to.
@MainActor
final class FakeLater: Later {
  private var planned: [@MainActor () -> Void] = []
  private(set) var delays: [Duration] = []
  func after(_ delay: Duration, _ action: @escaping @MainActor () -> Void) {
    delays.append(delay)
    planned.append(action)
  }

  func passFirst() {
    if !planned.isEmpty { planned.removeFirst()() }
  }

  func passAllButLast() {
    let now = planned.dropLast()
    planned = planned.suffix(1)
    for action in now { action() }
  }

  func pass() {
    let now = planned
    planned = []
    for action in now { action() }
  }
}

/// Displays with curves that can be taken, refused or lost.
@MainActor
final class FakeSurface: Surface {
  /// Bends a little, as a real profile does.
  static let profile = Curves(red: [0, 0.4, 1], green: [0, 0.5, 0.95], blue: [0, 0.6, 0.9])
  var refuses = false
  /// Says yes and does nothing.
  var ignores = false
  var tables: [UInt32: Curves] = [:]
  private(set) var covers: [UInt32: Double] = [:]
  private(set) var changes = 0

  func curves(of display: UInt32) -> Curves? { tables[display] ?? Self.profile }

  func set(_ curves: Curves, on display: UInt32) -> Bool {
    changes += 1
    if refuses { return false }
    if !ignores { tables[display] = curves }
    return true
  }

  func cover(_ display: UInt32, opacity: Double) {
    covers[display] = opacity == 0 ? nil : opacity
  }

  var clicked: (UInt32) -> Void = { _ in }
  private(set) var black: Set<UInt32> = []
  private(set) var laid = 0
  func blacken(_ display: UInt32, _ isBlack: Bool) {
    if isBlack { laid += 1 }
    if isBlack { black.insert(display) } else { black.remove(display) }
  }

  func top(of display: UInt32) -> Float? { curves(of: display)?.red.last }
}

@MainActor
final class FakeLight: OwnLight {
  var levels: [UInt32: Double] = [:]
  var refuses = false
  var isDeaf = false
  func level(of display: UInt32) -> Double? { levels[display] }
  func set(_ level: Double, on display: UInt32) -> Bool {
    if refuses { return false }
    if isDeaf { return true }
    levels[display] = level
    return true
  }
}

/// A display at the other end of a cable that speaks DDC/CI, as bytes.
final class FakeWire: Wire {
  enum Fault { case silent, echoes, wrongSum, answersLate, zeros }

  private struct State {
    var values: [Feature: UInt16]
    var fault: Fault?
    /// How many answers are lost before the first good one.
    var lost = 0
    var messages: [[UInt8]] = []
    var pending: [UInt8] = []
    var old: [UInt8] = []
    var changes = 0
    var most: [Feature: UInt16] = [:]
    var refusesChanges = false
    var ignoresChanges = false
  }

  private let state: Mutex<State>

  init(
    _ values: [Feature: UInt16], fault: Fault? = nil, lost: Int = 0,
    most: [Feature: UInt16] = [:]
  ) {
    state = Mutex(State(values: values, fault: fault, lost: lost, most: most))
  }

  /// Does not take any value, and says so.
  func refuseChanges() { state.withLock { $0.refusesChanges = true } }

  /// Stops answering.
  func goSilent() { state.withLock { $0.fault = .silent } }

  /// Says yes to every value and keeps the old one.
  func ignoreChanges() { state.withLock { $0.ignoresChanges = true } }

  var values: [Feature: UInt16] { state.withLock { $0.values } }
  var messages: [[UInt8]] { state.withLock { $0.messages } }
  var changes: Int { state.withLock { $0.changes } }

  static func reply(_ code: UInt8, result: UInt8, value: UInt16, most: UInt16 = 100) -> [UInt8] {
    let body: [UInt8] = [
      0x6e, 0x88, 2, result, code, 0, UInt8(most >> 8), UInt8(most & 0xff), UInt8(value >> 8),
      UInt8(value & 0xff),
    ]
    return body + [body.reduce(0x50, ^)]
  }

  func send(_ bytes: [UInt8]) -> Bool {
    state.withLock { state in
      state.messages.append(bytes)
      if state.refusesChanges, bytes[1] == 3 { return false }
      // The sum is over the address of the display and that of the host too.
      guard bytes.reduce(0x6e ^ 0x51, ^) == 0, bytes[0] == 0x80 | UInt8(bytes.count - 2) else {
        return true
      }
      let feature = Feature(rawValue: bytes[2])
      if state.ignoresChanges, bytes[1] == 3 { return true }
      if bytes[1] == 3, let feature, state.values[feature] != nil {
        state.values[feature] = UInt16(bytes[3]) << 8 | UInt16(bytes[4])
        state.changes += 1
      } else if bytes[1] == 1 {
        state.old = state.pending
        let value = feature.flatMap { state.values[$0] }
        state.pending = Self.reply(
          bytes[2], result: value == nil ? 1 : 0, value: value ?? 0,
          most: feature.flatMap { state.most[$0] } ?? 100)
      }
      return true
    }
  }

  func receive(_ count: Int) -> [UInt8]? {
    state.withLock { state in
      if state.lost > 0 {
        state.lost -= 1
        return nil
      }
      switch state.fault {
      case nil: return state.pending
      case .silent: return nil
      case .echoes:
        return Array(((state.messages.last ?? []) + Array(repeating: 0, count: 11)).prefix(11))
      case .wrongSum: return state.pending.dropLast() + [state.pending.last.map { $0 ^ 1 } ?? 0]
      case .answersLate: return state.old
      case .zeros: return Array(repeating: 0, count: 11)
      }
    }
  }
}

@MainActor
final class FakeWires: Wires {
  var wires: [UInt32: FakeWire] = [:]
  func wire(to display: UInt32) -> (any Wire)? { wires[display] }
}

@MainActor
final class FakeHotKeys: HotKeys {
  var changed: () -> Void = {}
  var problem: ShortcutProblem?
  private(set) var actions: [Shortcut: @MainActor () -> Void] = [:]
  private(set) var listening: Shortcut.Modifiers?
  private(set) var heard: (@MainActor (UInt16, ShortcutProblem?) -> Void)?

  func register(_ shortcut: Shortcut, action: @escaping @MainActor () -> Void)
    -> Result<HotKeyRegistration, ShortcutProblem>
  {
    if let problem { return .failure(problem) }
    actions[shortcut] = action
    return .success(HotKeyRegistration { [weak self] in self?.actions[shortcut] = nil })
  }

  func listen(
    with modifiers: Shortcut.Modifiers,
    heard: @escaping @MainActor (UInt16, ShortcutProblem?) -> Void
  ) -> HotKeyRegistration {
    listening = modifiers
    self.heard = heard
    return HotKeyRegistration { [weak self] in
      self?.listening = nil
      self?.heard = nil
    }
  }
}

@MainActor
final class FakeKeyboard: KeyboardKeys {
  var isAllowed = false
  private(set) var asked = 0
  private(set) var press: (@MainActor (KeyAction) -> Void)?
  func ask() { asked += 1 }

  func listen(_ heard: (@MainActor (KeyAction) -> Void)?) -> Bool {
    press = isAllowed ? heard : nil
    return press != nil
  }
}

@MainActor
final class FakeLogin: LoginItem {
  struct Refusal: Error {}
  var isEnabled = false
  var needsApproval = false
  var refuses = false

  func setEnabled(_ enabled: Bool) throws {
    if refuses { throw Refusal() }
    isEnabled = enabled
  }
}

@MainActor
final class FakeSurroundings: Surroundings {
  var pointed: UInt32? = 1
  var soundDisplay: String?
}

/// The whole application on made surroundings.
@MainActor
final class Stage {
  let displays: FakeDisplays
  let trials = FakeTrials()
  let surface = FakeSurface()
  let wires = FakeWires()
  let light = FakeLight()
  let around = FakeSurroundings()
  let hotKeys = FakeHotKeys()
  let keyboard = FakeKeyboard()
  let login = FakeLogin()
  let storage = FakeStorage()
  let later = FakeLater()
  var safeStart = false
  var boot = 7
  var process: Int32 = 100
  var alive: Set<Int32> = []
  var shown: [(window: NSWindow, display: UInt32?)] = []
  var indicated: [Indicator] = []
  private(set) lazy var application = {
    var host = Host(
      displays: displays, trials: trials, surface: surface, wires: wires, light: light,
      around: around, hotKeys: hotKeys, keyboard: keyboard, login: login, defaults: storage,
      character: { _ in "n" })
    host.later = later
    host.safeStart = safeStart
    host.boot = boot
    host.process = process
    host.isRunning = { [alive] in alive.contains($0) }
    host.present = { [weak self] in self?.shown.append(($0, $1)) }
    host.indicate = { [weak self] in self?.indicated.append($0) }
    return Application(host)
  }()

  init(_ all: [Display] = [display()]) { displays = FakeDisplays(all) }

  var menu: NSMenu {
    application.menu.menuNeedsUpdate(application.menu.menu)
    return application.menu.menu
  }
}
