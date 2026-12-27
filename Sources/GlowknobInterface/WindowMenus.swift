package import AppKit

/// The menus that belong to the windows. Nobody sees them, but their keys work.
@MainActor
package enum WindowMenus {
  package static func make() -> NSMenu {
    let application = NSMenu()
    application.addItem(
      withTitle: "Quit glowknob", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    let window = NSMenu(title: "Window")
    window.addItem(
      withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
    let menu = NSMenu()
    for submenu in [application, window] {
      let item = NSMenuItem()
      item.submenu = submenu
      menu.addItem(item)
    }
    return menu
  }
}
