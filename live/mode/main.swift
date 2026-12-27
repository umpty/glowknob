import CoreGraphics

print(
  CGDisplayCopyDisplayMode(CGMainDisplayID()).map(DisplayText.text) ?? "nothing", terminator: "")
