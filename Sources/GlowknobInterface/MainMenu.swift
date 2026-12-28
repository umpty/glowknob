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

  private final class InputChoice {
    let input: Input
    let display: UInt32

    init(_ input: Input, _ display: UInt32) {
      self.input = input
      self.display = display
    }
  }

  package let menu = NSMenu()
  package var showSettings: () -> Void = {}
  private let displays: any Displays
  private let switcher: Switcher
  private let lights: Lights
  private let controls: Controls
  private let arrangements: Arrangements
  private let blackout: Blackout
  private var refreshes: [UInt32: () -> Void] = [:]

  package init(
    displays: any Displays, switcher: Switcher, lights: Lights, controls: Controls,
    arrangements: Arrangements, blackout: Blackout
  ) {
    self.displays = displays
    self.switcher = switcher
    self.lights = lights
    self.controls = controls
    self.arrangements = arrangements
    self.blackout = blackout
    super.init()
    menu.autoenablesItems = false
    menu.delegate = self
    controls.changed = { [weak self] in self?.refreshes[$0]?() }
    build()
  }

  package func menuNeedsUpdate(_ menu: NSMenu) { if menu === self.menu { build() } }

  /// The displays are asked while somebody looks, and what they have appears when they answer.
  package func menuWillOpen(_ menu: NSMenu) {
    guard menu === self.menu else { return }
    for display in refreshes.keys { controls.ask(display) }
  }

  /// A menu that is open while a change begins or ends must not keep what it was built with.
  package func stateChanged() {
    let isIdle = switcher.state == .idle
    var rest = menu.items
    while let item = rest.popLast() {
      rest += item.submenu?.items ?? []
      if item.representedObject is Choice { item.isEnabled = isIdle }
      if item.action == #selector(putBack) {
        item.isEnabled = arrangements.changes?.isEmpty == false && isIdle
      }
    }
  }

  private func build() {
    menu.removeAllItems()
    refreshes = [:]
    let all = displays.all
    for display in all {
      if menu.numberOfItems > 0 { menu.addItem(.separator()) }
      add(display)
    }
    if all.isEmpty { menu.addItem(note("No display")) }
    if all.count > 1 {
      menu.addItem(.separator())
      menu.addItem(submenu("Arrangement", value: nil, arrangementItems()))
    }
    menu.addItem(.separator())
    let settings = item("Settings…", #selector(settingsItem))
    settings.keyEquivalent = ","
    menu.addItem(settings)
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
    addControls(display)
    menu.addItem(
      submenu("Resolution", value: Words.size(list.current.size), sizeItems(display)))
    let rates = list.rates.filter { $0.refreshRate > 0 }
    if let rate = rates.first(where: { $0 == list.current })?.refreshRate {
      menu.addItem(
        submenu(
          "Refresh Rate", value: Words.rate(rate),
          rates.map { choice(Words.rate($0.refreshRate), $0, display) }))
    }
    if displays.all.count > 1 { menu.addItem(blackItem(display)) }
  }

  private func addControls(_ display: Display) {
    let id = display.id
    let (lights, controls) = (lights, controls)
    let brightness = slider("Brightness", "sun.max") { lights.set($0, on: display) }
    let contrast = slider("Contrast", "circle.lefthalf.filled") {
      controls.set(.contrast, to: $0, on: id)
    }
    let volume = slider("Volume", "speaker.wave.2") { controls.set(.volume, to: $0, on: id) }
    let input = submenu("Input", value: nil, [])
    let refresh = { [weak self] in
      brightness.row.show(lights.level(of: display))
      for (feature, slider) in [(Feature.contrast, contrast), (.volume, volume)] {
        let share = controls.share(feature, of: id)
        slider.item.isHidden = share == nil
        if let share { slider.row.show(share) }
      }
      self?.showInput(of: id, in: input)
    }
    for item in [brightness.item, contrast.item, volume.item, input] { menu.addItem(item) }
    refresh()
    refreshes[id] = refresh
  }

  private func slider(
    _ name: String, _ symbol: String, _ changed: @escaping (Double) -> Void
  ) -> (item: NSMenuItem, row: SliderRow) {
    let item = NSMenuItem(title: name, action: nil, keyEquivalent: "")
    let row = SliderRow(name, symbol: symbol, value: 1, changed: changed)
    item.view = row
    return (item, row)
  }

  private func showInput(of display: UInt32, in item: NSMenuItem) {
    let value = controls.value(.input, of: display)
    let current = value.flatMap(Input.init(answer:))
    item.isHidden = value == nil
    item.badge = current.map { NSMenuItemBadge(string: $0.name) }
    item.submenu?.items = Input.allCases.map { input in
      let line = self.item(input.name, #selector(chooseInput))
      line.representedObject = InputChoice(input, display)
      line.state = input == current ? .on : .off
      return line
    }
  }

  private func blackItem(_ display: Display) -> NSMenuItem {
    let item = item("Black", #selector(switchBlack))
    item.representedObject = display.id
    item.state = blackout.black.contains(display.id) ? .on : .off
    item.isEnabled = blackout.isPossible(on: display.id)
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

  private func arrangementItems() -> [NSMenuItem] {
    let back = item("Put Back", #selector(putBack))
    back.isEnabled = arrangements.changes?.isEmpty == false && switcher.state == .idle
    let automatic = item("Put Back When Connected", #selector(switchPutsBack))
    automatic.state = arrangements.putsBack ? .on : .off
    let save = item(arrangements.hasOne ? "Save Again" : "Save", #selector(saveArrangement))
    save.isEnabled = arrangements.canSave
    return [
      save, back,
      .separator(), automatic,
    ]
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

  @objc private func chooseInput(_ sender: NSMenuItem) {
    guard let choice = sender.representedObject as? InputChoice, sender.state == .off else {
      return
    }
    controls.set(.input, toValue: choice.input.rawValue, on: choice.display)
  }

  @objc private func switchBlack(_ sender: NSMenuItem) {
    if let display = sender.representedObject as? UInt32 { blackout.toggle(display) }
  }

  @objc private func saveArrangement() { arrangements.save() }
  @objc private func putBack() { arrangements.putBack() }
  @objc private func switchPutsBack() { arrangements.putsBack.toggle() }

  @objc private func settingsItem() { showSettings() }

  @objc private func quitItem() { NSApp.terminate(nil) }
}
