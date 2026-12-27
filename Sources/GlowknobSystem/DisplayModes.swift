import CoreGraphics
import GlowknobCore

/// The modes as CoreGraphics has them.
enum DisplayModes {
  /// `kDisplayModeNativeFlag` of IOKit, which Swift does not see.
  private static let nativeFlag: UInt32 = 0x0200_0000

  static func all(of display: UInt32) -> [CGDisplayMode] {
    // Without this option the sharp modes are left out.
    let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
    return CGDisplayCopyAllDisplayModes(display, options) as? [CGDisplayMode] ?? []
  }

  static func current(of display: UInt32) -> Mode? { CGDisplayCopyDisplayMode(display).map(mode) }

  static func mode(_ mode: CGDisplayMode) -> Mode {
    Mode(
      id: mode.ioDisplayModeID, width: mode.width, height: mode.height,
      pixelWidth: mode.pixelWidth, pixelHeight: mode.pixelHeight, refreshRate: mode.refreshRate,
      isNative: mode.ioFlags & nativeFlag != 0, isUsable: mode.isUsableForDesktopGUI())
  }
}
