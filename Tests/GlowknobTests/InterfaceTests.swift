import AppKit
import GlowknobCore
import GlowknobInterface
import Testing

@MainActor
extension Stage {
  func item(_ path: String...) throws -> NSMenuItem {
    var menu: NSMenu? = self.menu
    var item: NSMenuItem?
    for title in path {
      item = menu?.items.first { $0.title == title }
      menu = item?.submenu
    }
    return try #require(item)
  }

  func hear(_ news: TrialNews?, from trial: Int? = nil) throws {
    let place = trial ?? trials.hear.count - 1
    try #require(trials.hear.indices.contains(place))
    trials.hear[place](news)
  }

  /// What the process of the last trial was told.
  func answers() throws -> [TrialAnswer] { try #require(trials.running.last).answers }

  func click(_ item: NSMenuItem) throws {
    #expect(item.isEnabled)
    let action = try #require(item.action as Selector?)
    #expect(NSApplication.shared.sendAction(action, to: item.target, from: item))
  }
}

@MainActor
struct InterfaceTests {
  @Test func eachDisplayHasItsSizesAndRates() throws {
    let stage = Stage([display(1, "Left"), display(2, "Right", current: Desk.sharp)])
    #expect(
      stage.menu.items.filter { !$0.isHidden }.map(\.title) == [
        "Left", "Brightness", "Resolution", "Refresh Rate", "Black", "", "Right", "Brightness",
        "Resolution",
        "Refresh Rate", "Black", "", "Arrangement", "", "Settings…",
        "Quit glowknob",
      ])
    #expect(try stage.item("Resolution").badge?.stringValue == "2560 × 1440")
    #expect(try stage.item("Refresh Rate").badge?.stringValue == "60 Hz")
    #expect(
      try stage.item("Refresh Rate").submenu?.items.map(\.title) == ["144 Hz", "60 Hz", "59.94 Hz"])
  }

  @Test func theSliderOfADisplayDimsThatDisplay() throws {
    let stage = Stage([display(1, "Left"), display(9, "Right")])
    let row = try #require(stage.menu.items.last { $0.title == "Brightness" }?.view)
    let slider = try #require(row.subviews.compactMap { $0 as? NSSlider }.first)
    #expect(slider.doubleValue == 1)
    #expect(slider.accessibilityLabel() == "Brightness")
    slider.doubleValue = 0
    #expect(slider.sendAction(slider.action, to: slider.target))
    #expect(stage.surface.top(of: 9) == 0.15)
    #expect(stage.surface.top(of: 1) == 1)
    stage.application.end()
    #expect(stage.surface.top(of: 9) == 1)
  }

  @Test func whatTheDisplayHasAppearsWhenItAnswers() async throws {
    let stage = Stage([display(1, "Left"), display(9, "Right")])
    stage.wires.wires[9] = FakeWire([.brightness: 30, .volume: 80, .input: 0x0f11])
    let menu = stage.menu
    let hidden = { menu.items.filter(\.isHidden).map(\.title) }
    #expect(hidden() == ["Contrast", "Volume", "Input", "Contrast", "Volume", "Input"])
    #expect(stage.wires.wires[9]?.messages.isEmpty == true)
    stage.application.menu.menuWillOpen(menu)
    await stage.application.controls.settle()
    #expect(hidden() == ["Contrast", "Volume", "Input", "Contrast"])
    let input = try #require(menu.items.last { $0.title == "Input" })
    #expect(input.badge?.stringValue == "HDMI 1")
    try stage.click(try #require(input.submenu?.items.last))
    try stage.click(try #require(input.submenu?.items.first { $0.state == .on }))
    await stage.application.controls.settle()
    #expect(stage.wires.wires[9]?.values[.input] == 0x1b)
    #expect(stage.wires.wires[9]?.changes == 1)
  }

  /// Some displays fail when they are asked while they start, wake up or are connected.
  @Test func nothingIsSentBeforeSomebodyLooks() async {
    let stage = Stage()
    let wire = FakeWire([.brightness: 30])
    stage.wires.wires[1] = wire
    stage.storage.values["light"] = ["key 1": 0.4]
    stage.application.start()
    stage.displays.changed()
    stage.application.lights.settle()
    for _ in 0..<5 { stage.later.pass() }
    await stage.application.controls.settle()
    #expect(wire.messages.isEmpty)
    #expect(stage.surface.top(of: 1) == 0.4)
    stage.application.menu.menuWillOpen(stage.menu)
    await stage.application.controls.settle()
    #expect(!wire.messages.isEmpty && wire.changes == 0)
  }

  @Test func sharpSizesComeFirst() throws {
    let stage = Stage()
    let sizes = try #require(try stage.item("Resolution").submenu)
    #expect(sizes.items.map(\.title) == ["2560 × 1440", "1280 × 720", "", "Not Sharp"])
    #expect(sizes.items.map(\.state) == [.off, .off, .off, .on])
    let plain = try stage.item("Resolution", "Not Sharp", "2560 × 1440")
    #expect(plain.state == .on)
    #expect(plain.badge?.stringValue == "Native")
  }

  @Test func aDisplayWithoutSharpSizesHasOneList() throws {
    let modes = [mode(1, 1920, 1080, at: 0), mode(2, 1280, 720, at: 0)]
    let stage = Stage([
      Display(id: 1, key: "1", name: "Old", list: ModeList(modes, current: modes[0]))
    ])
    #expect(
      try stage.item("Resolution").submenu?.items.map(\.title) == ["1920 × 1080", "1280 × 720"])
    #expect(!stage.menu.items.contains { $0.title == "Refresh Rate" })
  }

  @Test func saysWhenThereIsNoDisplay() {
    let stage = Stage([])
    #expect(stage.menu.items.first?.title == "No display")
  }

  @Test func asksOnTheDisplayThatChanged() throws {
    let stage = Stage([display(1, "Left"), display(9, "Right")])
    let right = try #require(stage.menu.items.last { $0.title == "Resolution" }?.submenu)
    try stage.click(try #require(right.items.first))
    #expect(stage.trials.wishes.first?.changes.first?.display == 9)
    #expect(stage.trials.wishes.first?.changes.first?.mode == Desk.sharp)
    #expect(stage.shown.isEmpty)
    try stage.hear(.on)
    #expect(stage.shown.map(\.display) == [9])
    #expect(try !stage.item("Resolution", "2560 × 1440").isEnabled)
    stage.displays.changed()
    #expect(stage.shown.count == 2)
    try stage.hear(.kept)
    try stage.hear(nil)
    #expect(stage.application.question == nil)
    #expect(stage.application.switcher.problem == nil)
    #expect(try stage.item("Resolution", "2560 × 1440").isEnabled)
  }

  private func ask(_ stage: Stage) throws -> NSWindow {
    try stage.click(stage.item("Refresh Rate", "144 Hz"))
    try stage.hear(.on)
    return try #require(stage.shown.last?.window)
  }

  private func key(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = [])
    throws -> NSEvent
  {
    try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
        context: nil, characters: characters, charactersIgnoringModifiers: characters,
        isARepeat: false, keyCode: code))
  }

  /// Nobody could answer a question that macOS hides because another application is in front.
  @Test func theQuestionIsSeenBehindOthers() throws {
    let window = try ask(Stage())
    #expect(!window.hidesOnDeactivate)
    #expect(window.level > .normal)
    #expect(!Indicator().window.hidesOnDeactivate)
  }

  /// A menu that is open while the change ends has to be told, or every size stays grey.
  @Test func anOpenMenuLearnsThatTheChangeIsOver() throws {
    let stage = Stage()
    stage.application.switcher.show(Desk.sharp, on: stage.displays.all[0])
    try stage.hear(.on)
    let menu = stage.menu
    func sizes() -> [NSMenuItem] {
      var rest = menu.items.first { $0.title == "Resolution" }?.submenu?.items ?? []
      var found: [NSMenuItem] = []
      while let item = rest.popLast() {
        rest += item.submenu?.items ?? []
        if item.submenu == nil && !item.isSeparatorItem { found.append(item) }
      }
      return found
    }
    #expect(!sizes().isEmpty && sizes().allSatisfy { !$0.isEnabled })
    try stage.hear(.back)
    try stage.hear(nil)
    #expect(sizes().allSatisfy { $0.isEnabled })
    #expect(sizes().contains { $0.isEnabled })
  }

  /// Two sliders at the same value look the same, and the one that Tab chose is lit as a menu lights an item.
  @Test func slidersLookAlikeAndTheChosenOneIsLit() throws {
    let stage = Stage([display(1, "Left"), display(2, "Right")])
    let rows = stage.menu.items.filter { $0.title == "Brightness" }.compactMap(\.view)
    #expect(rows.count == 2)
    let sliders = rows.compactMap { $0.subviews.compactMap { $0 as? NSSlider }.first }
    #expect(sliders.allSatisfy { $0.trackFillColor == .controlAccentColor })
    func edge(_ row: NSView) throws -> CGFloat {
      let rep = try #require(row.bitmapImageRepForCachingDisplay(in: row.bounds))
      row.cacheDisplay(in: row.bounds, to: rep)
      let scale = CGFloat(rep.pixelsWide) / row.bounds.width
      return try #require(rep.colorAt(x: Int(8 * scale), y: rep.pixelsHigh / 2)).alphaComponent
    }
    #expect(try edge(rows[0]) == 0)
    #expect(sliders[0].becomeFirstResponder())
    #expect(try edge(rows[0]) > 0)
    #expect(try edge(rows[1]) == 0)
    #expect(sliders[0].resignFirstResponder())
    #expect(try edge(rows[0]) == 0)
    // The menu may give the keyboard to the line and not to the slider in it.
    #expect(rows[1].becomeFirstResponder())
    #expect(try edge(rows[1]) > 0)
    #expect(rows[1].resignFirstResponder())
    #expect(try edge(rows[1]) == 0)
  }

  @Test func theArrowKeysMoveASlider() throws {
    let stage = Stage()
    let row = try #require(stage.menu.items.first { $0.title == "Brightness" }?.view)
    let slider = try #require(row.subviews.compactMap { $0 as? NSSlider }.first)
    #expect(row.acceptsFirstResponder)
    func press(_ code: UInt16) throws {
      row.keyDown(with: try key("", code, []))
    }
    try press(123)
    try press(123)
    #expect(slider.doubleValue == 0.875)
    try press(124)
    #expect(slider.doubleValue == 0.9375)
    for _ in 0..<40 { try press(123) }
    #expect(slider.doubleValue == 0)
    stage.later.pass()
    #expect(stage.surface.top(of: 1) == 0.15)
    try press(0)
    #expect(slider.doubleValue == 0)
  }

  @Test func onlyKeepKeeps() throws {
    let stage = Stage()
    #expect(try ask(stage).performKeyEquivalent(with: key("k", 40, .command)))
    #expect(try stage.answers() == [.keep])
  }

  @Test func returnGoesBack() throws {
    let stage = Stage()
    #expect(try ask(stage).performKeyEquivalent(with: key("\r", 36)))
    #expect(try stage.answers() == [.goBack])
  }

  @Test func escapeGoesBack() throws {
    let stage = Stage()
    let window = try ask(stage)
    window.cancelOperation(nil)
    #expect(try stage.answers() == [.goBack])
    #expect(stage.application.question == nil)
  }

  @Test func saysWhatWentWrong() throws {
    let stage = Stage()
    for (news, text) in [
      (TrialNews.refused, "Refused by macOS"), (.stuck, "macOS chose something else"),
    ] {
      try stage.click(stage.item("Refresh Rate", "144 Hz"))
      try stage.hear(news)
      try stage.hear(nil)
      #expect(stage.menu.items.dropFirst().first?.title == text)
    }
    _ = try ask(stage)
    try stage.hear(nil)
    #expect(stage.application.question == nil)
    #expect(stage.menu.items.dropFirst().first?.title == "Could not change, nothing was kept")
    stage.trials.starts = false
    try stage.click(stage.item("Refresh Rate", "144 Hz"))
    #expect(stage.application.switcher.problem?.reason == .died)
    #expect(stage.application.switcher.state == .idle)
  }

  /// A frozen process would keep its change for ever.
  @Test func aFrozenProcessIsEnded() throws {
    let stage = Stage()
    _ = try ask(stage)
    #expect(stage.trials.running.first?.isKilled == false)
    stage.later.pass()
    #expect(stage.trials.running.first?.isKilled == true)
    try stage.hear(nil)
    #expect(stage.application.question == nil)
    _ = try ask(stage)
    #expect(stage.trials.running.last?.isKilled == false)
  }

  @Test func newsOfAnEarlierTrialIsNotHeard() throws {
    let stage = Stage()
    _ = try ask(stage)
    try stage.hear(nil)
    _ = try ask(stage)
    try stage.hear(nil, from: 0)
    #expect(stage.application.question != nil)
  }

  /// With GLOWKNOB_PICTURES set, the pictures are written into that folder.
  @Test func drawsTheQuestion() throws {
    let stage = Stage()
    let window = try ask(stage)
    for (look, name) in [(NSAppearance.Name.aqua, "light"), (.darkAqua, "dark")] {
      window.appearance = NSAppearance(named: look)
      window.layoutIfNeeded()
      let inner = try #require(window.contentView)
      // SAFETY: AppKit keeps the frame of the window for as long as its content is in it.
      let content = unsafe inner.superview ?? inner
      let picture = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
      content.cacheDisplay(in: content.bounds, to: picture)
      #expect(picture.size.width == 320)
      try save(picture, "question-\(name)")
    }
    #expect(!window.isVisible)
  }

  @Test func drawsTheMark() throws {
    #expect(Mark.image.isTemplate)
    let data = try #require(Mark.image.tiffRepresentation)
    try save(try #require(NSBitmapImageRep(data: data)), "mark")
  }

  private func save(_ picture: NSBitmapImageRep, _ name: String) throws {
    guard let folder = ProcessInfo.processInfo.environment["GLOWKNOB_PICTURES"] else { return }
    try picture.representation(using: .png, properties: [:])?.write(
      to: URL(filePath: folder).appending(path: "\(name).png"))
  }
}
