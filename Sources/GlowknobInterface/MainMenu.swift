package import AppKit
package import GlowknobCore

/// The menu behind the icon: for each display its name, its sizes and its refresh rates.
@MainActor
package final class MainMenu: NSObject, NSMenuDelegate {
  private final class Choice {
    let mode: Mode
    let display: Display

    init(_ mode: Mode, _ display: Display) {
      self.mode = mode
      self.display = display
    }
  }

  package let menu = NSMenu()
  private let displays: any Displays
  private let switcher: Switcher
  private let lights: Lights

  package init(displays: any Displays, switcher: Switcher, lights: Lights) {
    self.displays = displays
    self.switcher = switcher
    self.lights = lights
    super.init()
    menu.autoenablesItems = false
    menu.delegate = self
    build()
  }

  package func menuNeedsUpdate(_ menu: NSMenu) { if menu === self.menu { build() } }

  private func build() {
    menu.removeAllItems()
    let all = displays.all
    for display in all { add(display) }
    if all.isEmpty { menu.addItem(note("No display")) }
    menu.addItem(.separator())
    let quit = item("Quit glowknob", #selector(quitItem))
    quit.keyEquivalent = "q"
    menu.addItem(quit)
  }

  private func add(_ display: Display) {
    let list = display.list
    menu.addItem(.sectionHeader(title: display.name))
    if let problem = switcher.problem, problem.display == display.id {
      menu.addItem(note(Words.problem(problem.reason)))
    }
    menu.addItem(brightnessItem(display))
    menu.addItem(
      submenu("Resolution", value: Words.size(list.current.size), sizeItems(display)))
    let rates = list.rates.filter { $0.refreshRate > 0 }
    if let rate = rates.first(where: { $0 == list.current })?.refreshRate {
      menu.addItem(
        submenu(
          "Refresh Rate", value: Words.rate(rate),
          rates.map { choice(Words.rate($0.refreshRate), $0, display) }))
    }
  }

  private func brightnessItem(_ display: Display) -> NSMenuItem {
    let item = NSMenuItem(title: "Brightness", action: nil, keyEquivalent: "")
    item.view = SliderRow("Brightness", symbol: "sun.max", value: lights.level(of: display)) {
      [lights] in lights.set($0, on: display)
    }
    return item
  }

  /// The sharp sizes, and the others one step further. A display without sharp ones has a single list.
  private func sizeItems(_ display: Display) -> [NSMenuItem] {
    let sizes = display.list.sizes
    let sharp = sizes.filter(\.isSharp)
    let others = sizes.filter { !$0.isSharp }
    guard !sharp.isEmpty, !others.isEmpty else { return sizes.compactMap { sizeItem($0, display) } }
    let rest = submenu("Not Sharp", value: nil, others.compactMap { sizeItem($0, display) })
    rest.state = display.list.current.size.isSharp ? .off : .on
    return sharp.compactMap { sizeItem($0, display) } + [.separator(), rest]
  }

  private func sizeItem(_ size: Size, _ display: Display) -> NSMenuItem? {
    guard let mode = display.list.mode(for: size) else { return nil }
    let item = choice(Words.size(size), mode, display)
    if display.list.nativeSizes.contains(size) { item.badge = NSMenuItemBadge(string: "Native") }
    return item
  }

  private func choice(_ title: String, _ mode: Mode, _ display: Display) -> NSMenuItem {
    let item = item(title, #selector(choose))
    item.representedObject = Choice(mode, display)
    item.state = mode == display.list.current ? .on : .off
    item.isEnabled = switcher.state == .idle
    return item
  }

  private func submenu(_ title: String, value: String?, _ items: [NSMenuItem]) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    let submenu = NSMenu()
    submenu.autoenablesItems = false
    submenu.items = items
    item.submenu = submenu
    item.badge = value.map { NSMenuItemBadge(string: $0) }
    return item
  }

  private func note(_ text: String) -> NSMenuItem {
    let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
    item.isEnabled = false
    return item
  }

  private func item(_ title: String, _ action: Selector) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
    item.target = self
    return item
  }

  @objc private func choose(_ sender: NSMenuItem) {
    guard let choice = sender.representedObject as? Choice else { return }
    switcher.show(choice.mode, on: choice.display)
  }

  @objc private func quitItem() { NSApp.terminate(nil) }
}
