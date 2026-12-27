import AppKit
import ColorSync
package import GlowknobCore

@MainActor
package final class SystemDisplays: Displays {
  private static let most: UInt32 = 32
  /// A change comes as a burst of calls, one or more for each display.
  private static let calm = Duration.milliseconds(100)

  package var changed: () -> Void = {}
  private var telling: Task<Void, Never>?

  package init() {
    // SAFETY: this object lives as long as the application, so the unretained pointer stays valid.
    let myself = unsafe Unmanaged.passUnretained(self).toOpaque()
    unsafe CGDisplayRegisterReconfigurationCallback(
      { _, flags, context in
        guard !flags.contains(.beginConfigurationFlag), let context = unsafe context else { return }
        let address = UInt(bitPattern: context)
        // CoreGraphics calls from the run loop of the application, which is that of the main thread.
        MainActor.assumeIsolated {
          guard let pointer = unsafe UnsafeRawPointer(bitPattern: address) else { return }
          unsafe Unmanaged<SystemDisplays>.fromOpaque(pointer).takeUnretainedValue().tell()
        }
      }, myself)
  }

  package var all: [Display] {
    let names = Dictionary(
      NSScreen.screens.compactMap { screen in screen.number.map { ($0, screen.localizedName) } },
      uniquingKeysWith: { first, _ in first })
    return Display.numbered(
      Self.connected.compactMap { id in
        guard let current = DisplayModes.current(of: id) else { return nil }
        let modes = DisplayModes.all(of: id).map(DisplayModes.mode)
        return Display(
          id: id, key: Self.key(of: id), name: names[id] ?? "Display",
          list: ModeList(modes, current: current))
      })
  }

  private static var connected: [UInt32] {
    var list = [CGDirectDisplayID](repeating: 0, count: Int(most))
    var count: UInt32 = 0
    // SAFETY: the list has room for as many numbers as the call is told.
    guard unsafe CGGetOnlineDisplayList(most, &list, &count) == .success else { return [] }
    return Array(list.prefix(Int(count)))
  }

  private static func key(of display: UInt32) -> String {
    // SAFETY: the call hands over a reference, which is taken here.
    let uuid = unsafe CGDisplayCreateUUIDFromDisplayID(display)?.takeRetainedValue()
    return uuid.flatMap { CFUUIDCreateString(nil, $0) as String? } ?? "\(display)"
  }

  private func tell() {
    telling?.cancel()
    telling = Task { [weak self] in
      try? await Task.sleep(for: Self.calm)
      if !Task.isCancelled { self?.changed() }
    }
  }
}

extension NSScreen {
  package var number: UInt32? {
    (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
  }
}
