import AppKit
import GlowknobCore
import GlowknobInterface
import Testing

@MainActor
extension Stage {
  fileprivate func press(_ shortcut: Shortcut) throws {
    let action = try #require(hotKeys.actions[shortcut])
    action()
  }
}

@MainActor
struct KeyTests {
  private let first = Shortcut(keyCode: 125, character: nil, modifiers: [.control, .option])
  private let second = Shortcut(keyCode: 126, character: nil, modifiers: [.control, .option])

  @Test func aShortcutDimsTheDisplayWithThePointer() throws {
    let stage = Stage([display(1), display(9, "Other")])
    stage.application.start()
    stage.application.settings.setShortcut(first, for: .darker)
    stage.around.pointed = 9
    try stage.press(first)
    #expect(abs((stage.surface.top(of: 9) ?? 0) - Float(1 - 0.85 / 16)) < 0.001)
    #expect(stage.surface.top(of: 1) == 1)
    #expect(stage.indicated.count == 1)
    stage.around.pointed = nil
    try stage.press(first)
    #expect(stage.indicated.count == 1)
  }

  /// The first press must not dim with curves what the display can do itself.
  @Test func theFirstPressAsksTheDisplay() async throws {
    let stage = Stage()
    let wire = FakeWire([.brightness: 100])
    stage.wires.wires[1] = wire
    stage.application.start()
    #expect(wire.messages.isEmpty)
    stage.application.settings.setShortcut(first, for: .darker)
    try stage.press(first)
    try stage.press(first)
    await stage.application.controls.settle()
    for _ in 0..<3 { stage.later.pass() }
    await stage.application.controls.settle()
    #expect(wire.values[.brightness] == 84)
    #expect(stage.surface.changes == 0)
  }

  @Test func aSilentDisplayIsDimmedAllTheSame() async throws {
    let stage = Stage()
    stage.wires.wires[1] = FakeWire([:], fault: .silent)
    stage.application.settings.setShortcut(first, for: .darker)
    try stage.press(first)
    await stage.application.controls.settle()
    #expect((stage.surface.top(of: 1) ?? 1) < 1)
  }

  @Test func keysOfTheKeyboardWaitForMacOS() {
    let stage = Stage()
    let settings = stage.application.settings
    stage.application.start()
    settings.setUsesKeyboardKeys(true)
    #expect(stage.keyboard.asked == 1)
    #expect(settings.keyboardProblem != nil)
    settings.refresh()
    #expect(stage.keyboard.asked == 1)
    stage.keyboard.isAllowed = true
    settings.refresh()
    #expect(settings.keyboardProblem == nil)
    stage.keyboard.press?(.darker)
    #expect(stage.indicated.count == 1)
    settings.setUsesKeyboardKeys(false)
    #expect(stage.keyboard.press == nil)
  }

  /// macOS hears the same key, and two steps would be made of one.
  @Test func leavesTheOwnDisplaysToMacOS() throws {
    let stage = Stage()
    stage.light.levels[1] = 0.5
    stage.keyboard.isAllowed = true
    stage.application.settings.setUsesKeyboardKeys(true)
    stage.keyboard.press?(.darker)
    #expect(stage.light.levels[1] == 0.5)
    stage.application.settings.setShortcut(first, for: .darker)
    try stage.press(first)
    #expect((stage.light.levels[1] ?? 1) < 0.5)
  }

  @Test func theVolumeKeysAreForTheDisplayWithTheSound() async throws {
    let stage = Stage([display(1), display(9, "Other")])
    let wire = FakeWire([.volume: 50])
    stage.wires.wires[9] = wire
    stage.keyboard.isAllowed = true
    stage.application.settings.setUsesKeyboardKeys(true)
    stage.keyboard.press?(.louder)
    await stage.application.controls.settle()
    #expect(wire.changes == 0)
    stage.around.soundDisplay = "Other"
    stage.keyboard.press?(.louder)
    await stage.application.controls.settle()
    #expect(wire.values[.volume] == 56)
    stage.around.soundDisplay = "Desk"
    stage.keyboard.press?(.louder)
    await stage.application.controls.settle()
    #expect(wire.changes == 1)
  }

  @Test func oneShortcutHasOneAction() {
    let stage = Stage()
    let settings = stage.application.settings
    settings.setShortcut(first, for: .darker)
    settings.setShortcut(first, for: .brighter)
    #expect(settings.problem(of: .brighter) == "⌃⌥↓ used by another line")
    #expect(settings.preferences.shortcuts == [.darker: first])
    settings.setShortcut(second, for: .brighter)
    #expect(settings.problem(of: .brighter) == nil)
    settings.setShortcut(nil, for: .darker)
    #expect(settings.preferences.shortcuts == [.brighter: second])
    stage.hotKeys.problem = .usedByApplication
    settings.setShortcut(first, for: .darker)
    #expect(settings.problem(of: .darker) == "⌃⌥↓ used by another application")
    #expect(settings.preferences.shortcuts == [.brighter: second])
    settings.refresh()
    #expect(settings.problem(of: .brighter) == "Used by another application")
  }

  @Test func remembersTheKeys() {
    let storage = FakeStorage()
    let store = PreferencesStore(defaults: storage)
    store.update {
      $0.shortcuts[.louder] = first
      $0.usesKeyboardKeys = true
    }
    #expect(PreferencesStore(defaults: storage).current == store.current)
    storage.values["shortcut.louder"] = "nonsense"
    #expect(PreferencesStore(defaults: storage).current.shortcuts.isEmpty)
    #expect(PreferencesStore(defaults: storage).current.usesKeyboardKeys)
  }

  @Test func opensAtLoginWhenMacOSSaysSo() {
    let stage = Stage()
    let settings = stage.application.settings
    settings.setOpensAtLogin(true)
    #expect(settings.opensAtLogin && settings.loginProblem == nil)
    settings.setOpensAtLogin(false)
    stage.login.refuses = true
    settings.setOpensAtLogin(true)
    #expect(!settings.opensAtLogin && settings.loginProblem == "Refused by macOS")
    stage.login.needsApproval = true
    settings.setOpensAtLogin(true)
    #expect(settings.loginProblem == "Allow it in System Settings, Login Items")
  }

  @Test func drawsTheSettingsAndTheIndicator() throws {
    let stage = Stage()
    stage.application.start()
    for isFull in [false, true] {
      if isFull {
        stage.application.settings.setShortcut(first, for: .darker)
        stage.hotKeys.problem = .usedByApplication
        stage.hotKeys.changed()
        stage.application.settings.setUsesKeyboardKeys(true)
      } else {
        try stage.click(stage.item("Settings…"))
      }
      let window = try #require(stage.shown.last?.window)
      for (look, name) in Picture.looks {
        let picture = try Picture.draw(
          window, "settings-\(isFull ? "full" : "first")-\(name)", look)
        #expect(picture.size.width >= 480)
      }
    }
    let indicator = Indicator()
    indicator.prepare(.darker, level: 0.4, in: CGRect(x: 0, y: 0, width: 1000, height: 800))
    #expect(indicator.window.frame.midX == 500)
    for (look, name) in Picture.looks {
      _ = try Picture.draw(indicator.window, "indicator-\(name)", look)
    }
  }
}

/// Draws windows without showing them. With GLOWKNOB_PICTURES set, they are written into that folder.
@MainActor
enum Picture {
  static let looks: [(NSAppearance.Name, String)] = [(.aqua, "light"), (.darkAqua, "dark")]
  private static let turn: TimeInterval = 0.1

  @discardableResult
  static func draw(_ window: NSWindow, _ name: String, _ look: NSAppearance.Name) throws
    -> NSBitmapImageRep
  {
    window.appearance = NSAppearance(named: look)
    window.layoutIfNeeded()
    // SwiftUI follows in the next turn of the run loop.
    RunLoop.main.run(until: Date(timeIntervalSinceNow: turn))
    let content = try #require(window.contentView)
    // SAFETY: AppKit keeps the frame of the window for as long as its content is in it.
    let view = unsafe content.superview ?? content
    view.displayIfNeeded()
    let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: picture)
    try save(picture, name)
    #expect(!window.isVisible)
    return picture
  }

  static func save(_ picture: NSBitmapImageRep, _ name: String) throws {
    guard let folder = ProcessInfo.processInfo.environment["GLOWKNOB_PICTURES"] else { return }
    try picture.representation(using: .png, properties: [:])?.write(
      to: URL(filePath: folder).appending(path: "\(name).png"))
  }
}
