import AppKit
import GlowknobCore
import GlowknobInterface
import GlowknobSystem
import Testing

@MainActor
struct KeyTests {
  private func action(of key: Int, state: Int, subtype: Int16 = 8) throws -> KeyAction? {
    let event = try #require(
      NSEvent.otherEvent(
        with: .systemDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
        context: nil, subtype: subtype, data1: key << 16 | state << 8, data2: -1)?.cgEvent)
    return MediaKey.action(event.type, event)
  }

  @Test func knowsTheKeysOfTheKeyboard() throws {
    #expect(
      try [0, 1, 2, 3, 7, 16].map { try action(of: $0, state: 0xa) } == [
        .louder, .quieter, .brighter, .darker, nil, nil,
      ])
    #expect(try action(of: 3, state: 0xb) == nil)
    #expect(try action(of: 3, state: 0xa, subtype: 7) == nil)
  }

  @Test func takesNoNoticeOfTyping() throws {
    for code in CGKeyCode(0)..<144 {
      let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true))
      #expect(MediaKey.action(.keyDown, event) == nil)
    }
    let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 145, keyDown: true))
    #expect(MediaKey.action(.keyDown, event) == .darker)
  }

  @Test func knowsWhereTheKeysAre() throws {
    let french = try #require(KeyboardMap.named("com.apple.keylayout.French"))
    let a = Shortcut(keyCode: 0, character: "a", modifiers: .command)
    #expect(a.keyCode(in: french) == 12)
    #expect(KeyboardMap.named("nothing") == nil)
  }

  @Test func knowsTheKeysOfTheSystem() {
    let on: [String: Any] = [
      "kHISymbolicHotKeyCode": 49, "kHISymbolicHotKeyModifiers": 256,
      "kHISymbolicHotKeyEnabled": true,
    ]
    let off = on.merging(["kHISymbolicHotKeyEnabled": false]) { $1 }
    #expect(Keys.enabled(in: [on, off, [:]]) == [Keys(code: 49, modifiers: 256)])
    #expect(CarbonHotKeys.carbon([.command, .control, .option, .shift]) == 256 | 4096 | 2048 | 512)
  }

  @Test func aShortcutIsHeldAndLetGo() throws {
    let keys = CarbonHotKeys()
    let shortcut = Shortcut(
      keyCode: 90, character: nil, modifiers: [.command, .control, .option, .shift])
    let held = try keys.register(shortcut) {}.get()
    held.release()
    let again = try keys.register(shortcut) {}.get()
    again.release()
  }

  @Test func looksAround() {
    let around = SystemSurroundings()
    _ = around.soundDisplay
    if let pointed = around.pointed {
      #expect(SystemDisplays().all.contains { $0.id == pointed })
    }
  }
}
