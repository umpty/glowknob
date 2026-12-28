import AppKit
import GlowknobSystem
import Testing

/// Names a display that does not exist, so no picture gets darker and no window is made.
@MainActor
struct SurfaceTests {
  @Test func leavesADisplayThatIsNotThereAlone() {
    let surface = SystemSurface()
    #expect(surface.curves(of: 0xdead) == nil)
    let windows = NSApplication.shared.windows.count
    surface.cover(0xdead, opacity: 0.5)
    surface.cover(0xdead, opacity: 0)
    #expect(NSApplication.shared.windows.count == windows)
  }
}
