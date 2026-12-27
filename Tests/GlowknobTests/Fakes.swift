import AppKit
import GlowknobCore
import GlowknobInterface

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

func display(_ id: UInt32 = 1, _ name: String = "Desk", current: Mode = Desk.plain) -> Display {
  Display(id: id, key: "\(id)", name: name, list: ModeList(Desk.modes, current: current))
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
    func answer(_ answer: TrialAnswer) { answers.append(answer) }
  }

  var starts = true
  private(set) var wishes: [ModeWish] = []
  private(set) var running: [Running] = []
  private(set) var hear: [@MainActor (TrialNews?) -> Void] = []

  func start(_ wish: ModeWish, heard: @escaping @MainActor (TrialNews?) -> Void)
    -> (any RunningTrial)?
  {
    guard starts else { return nil }
    wishes.append(wish)
    running.append(Running())
    hear.append(heard)
    return running.last
  }
}

/// A display that does what macOS would do, or what it should not do.
final class FakeMachine: TrialMachine {
  enum Fault { case refuses, ignores, choosesAnother, losesItWhenKept, neverGoesBack }

  var fault: Fault?
  var answer = TrialAnswer.silence
  private(set) var shown: Mode
  private(set) var lasting: Mode
  private(set) var told: [TrialNews] = []
  private(set) var seconds: Int?
  /// The mode that was on the display while the question was open.
  private(set) var asked: Mode?

  init(_ mode: Mode = Desk.plain) { (shown, lasting) = (mode, mode) }

  func modes(of display: UInt32) -> [Mode] { display == 1 ? Desk.modes : [] }
  func current(of display: UInt32) -> Mode? { display == 1 ? shown : nil }

  func set(_ mode: Mode, on display: UInt32, lasting: Bool) -> Bool {
    let isBack = mode == self.lasting
    if fault == .refuses, !isBack { return false }
    if fault == .neverGoesBack, isBack { return true }
    if fault == .ignores { return true }
    if fault == .losesItWhenKept, lasting {
      shown = Desk.film
      return true
    }
    shown = fault == .choosesAnother && !isBack ? Desk.film : mode
    if lasting { self.lasting = mode }
    return true
  }

  func shows(_ mode: Mode, on display: UInt32) -> Bool { shown.looksLike(mode) }

  func answer(within seconds: Int) -> TrialAnswer {
    self.seconds = seconds
    asked = shown
    return answer
  }

  func tell(_ news: TrialNews) { told.append(news) }
}
