package import AppKit
package import GlowknobCore
package import GlowknobInterface

/// The keys that are listened to, as macOS describes them.
package enum MediaKey {
  static let systemDefined: UInt32 = 14
  private static let mediaKeys: Int16 = 8
  private static let isDown = 0xa
  /// `NX_KEYTYPE` numbers of the keys, as IOKit has them.
  private static let mediaActions: [Int: KeyAction] = [
    0: .louder, 1: .quieter, 2: .brighter, 3: .darker,
  ]
  /// The brightness keys of some keyboards arrive as keys that type nothing.
  private static let keyActions: [Int64: KeyAction] = [144: .brighter, 145: .darker]

  /// What a key means, and nothing for every other key. No other key is looked at or kept.
  package static func action(_ type: CGEventType, _ event: CGEvent) -> KeyAction? {
    if type == .keyDown { return keyActions[event.getIntegerValueField(.keyboardEventKeycode)] }
    guard type.rawValue == systemDefined, let event = NSEvent(cgEvent: event),
      event.subtype.rawValue == mediaKeys, event.data1 >> 8 & 0xff == isDown
    else { return nil }
    return mediaActions[event.data1 >> 16 & 0xffff]
  }
}

/// Listens to the keyboard next to macOS. It takes no key away and changes none, so nothing is left when it ends.
@MainActor
package final class SystemKeyboardKeys: KeyboardKeys {
  private var heard: (@MainActor (KeyAction) -> Void)?
  private var tap: CFMachPort?
  private var source: CFRunLoopSource?

  package init() {}

  package var isAllowed: Bool { CGPreflightListenEventAccess() }

  package func ask() { CGRequestListenEventAccess() }

  package func listen(_ heard: (@MainActor (KeyAction) -> Void)?) -> Bool {
    self.heard = heard
    guard heard != nil, isAllowed else {
      stop()
      return false
    }
    if let tap, CGEvent.tapIsEnabled(tap: tap) { return true }
    stop()
    return start()
  }

  private func start() -> Bool {
    let mask =
      CGEventMask(1) << MediaKey.systemDefined | CGEventMask(1) << CGEventType.keyDown.rawValue
    // SAFETY: this object lives as long as the application, so the unretained pointer stays valid.
    let myself = unsafe Unmanaged.passUnretained(self).toOpaque()
    let tap = unsafe CGEvent.tapCreate(
      tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
      eventsOfInterest: mask,
      callback: { _, type, event, context in
        let action = MediaKey.action(type, event)
        let isOff = type == .tapDisabledByTimeout || type == .tapDisabledByUserInput
        if action != nil || isOff, let context = unsafe context {
          let address = UInt(bitPattern: context)
          // The source is on the run loop of the main thread.
          MainActor.assumeIsolated {
            guard let pointer = unsafe UnsafeRawPointer(bitPattern: address) else { return }
            let keys = unsafe Unmanaged<SystemKeyboardKeys>.fromOpaque(pointer)
              .takeUnretainedValue()
            if isOff, let tap = keys.tap { CGEvent.tapEnable(tap: tap, enable: true) }
            if let action { keys.heard?(action) }
          }
        }
        return unsafe Unmanaged.passUnretained(event)
      }, userInfo: myself)
    guard let tap else { return false }
    self.tap = tap
    source = CFMachPortCreateRunLoopSource(nil, tap, 0)
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    return true
  }

  private func stop() {
    if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
    if let tap { CFMachPortInvalidate(tap) }
    (tap, source) = (nil, nil)
  }
}
