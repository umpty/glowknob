import AppKit
import Foundation

// Uses the installed application the way a person does, and asks macOS what became of the display.
guard ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true" else {
  print("live tests change the display, so they only run on a worker of GitHub")
  exit(2)
}

let identifier = "io.github.umpty.glowknob"
let program = "/Applications/glowknob.app/Contents/MacOS/glowknob"
let out = URL(filePath: CommandLine.arguments[1])
var failures = 0

func check(_ name: String, _ isRight: Bool, _ detail: @autoclosure () -> String = "") {
  print("\(isRight ? "ok  " : "FAIL") \(name) \(detail())")
  if !isRight { failures += 1 }
}

func wait(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

func waitFor(_ limit: Double = 10, _ condition: () -> Bool) -> Double? {
  let start = ContinuousClock.now
  while !condition() {
    if ContinuousClock.now - start > .seconds(limit) { return nil }
    usleep(20_000)
  }
  return (ContinuousClock.now - start) / .seconds(1)
}

@discardableResult
func run(_ program: String, _ arguments: [String]) -> String {
  let process = Process()
  process.executableURL = URL(filePath: program)
  process.arguments = arguments
  let pipe = Pipe()
  process.standardOutput = pipe
  try? process.run()
  let output = try? pipe.fileHandleForReading.readToEnd()
  process.waitUntilExit()
  return String(decoding: output ?? Data(), as: UTF8.self)
}

func picture(_ name: String) {
  run("/usr/sbin/screencapture", ["-x", out.appending(path: "\(name).png").path])
}

// MARK: The displays

struct Shown: Equatable {
  let id: String
  let mode: String
  let place: String
  /// The light at the top of the curves, in percent.
  let light: Int
}

/// Asked in a process of its own, because a program without a run loop is told what was there before.
func displays() -> [Shown] {
  run(out.deletingLastPathComponent().appending(path: "mode").path, []).split(separator: "\n")
    .compactMap { line in
      let words = line.split(separator: " ").map(String.init)
      guard words.count == 4, let light = Int(words[3]) else { return nil }
      return Shown(id: words[0], mode: words[1], place: words[2], light: light)
    }
}

func main() -> Shown? { displays().first }
func shown() -> String { main()?.mode ?? "" }
func light() -> Int { main()?.light ?? -1 }

// MARK: The menu

func running() -> NSRunningApplication? {
  NSRunningApplication.runningApplications(withBundleIdentifier: identifier).first {
    !$0.isTerminated
  }
}

func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
  var value: AnyObject?
  AXUIElementCopyAttributeValue(element, name as CFString, &value)
  return value
}

func children(_ element: AXUIElement) -> [AXUIElement] {
  attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
}

func name(_ element: AXUIElement) -> String {
  attribute(element, kAXTitleAttribute) as? String ?? ""
}

/// The name of a line in a menu can have its badge behind it, after a comma.
func isNamed(_ element: AXUIElement, _ label: String) -> Bool {
  name(element) == label || name(element).hasPrefix("\(label), ")
}

func press(_ element: AXUIElement?) -> Bool {
  element.map { AXUIElementPerformAction($0, kAXPressAction as CFString) == .success } ?? false
}

func statusItem() -> AXUIElement? {
  guard let running = running(),
    let bar = attribute(
      AXUIElementCreateApplication(running.processIdentifier), "AXExtrasMenuBar")
  else { return nil }
  return children(unsafeDowncast(bar, to: AXUIElement.self)).first
}

func menuItems() -> [AXUIElement] {
  statusItem().flatMap { children($0).first }.map(children) ?? []
}

func openMenu() -> Bool {
  guard let item = statusItem() else { return false }
  // The call returns when the menu is closed again, so nobody waits for it.
  DispatchQueue.global().async { _ = press(item) }
  return waitFor(5) { !menuItems().isEmpty } != nil
}

func key(_ code: Int) {
  run("/usr/bin/osascript", ["-e", "tell application \"System Events\" to key code \(code)"])
  wait(0.3)
}

func sizes() -> [AXUIElement] {
  menuItems().first { isNamed($0, "Resolution") }.flatMap { children($0).first }.map(children) ?? []
}

/// Every size that can be chosen, also those one step further.
func choices() -> [AXUIElement] {
  sizes().flatMap { item in children(item).first.map(children) ?? [item] }
    .filter { name($0).contains(" × ") }
}

func isMarked(_ item: AXUIElement) -> Bool {
  attribute(item, kAXMenuItemMarkCharAttribute) as? String != nil
}

/// Chooses another size than the one in use.
func chooseAnother() -> String? {
  // Just after a change the sizes are grey for a moment, and pressing a grey line does nothing and says yes.
  for _ in 0..<3 {
    guard openMenu() else { return nil }
    var found: AXUIElement?
    _ = waitFor(5) {
      found = choices().first {
        !isMarked($0) && !name($0).hasPrefix("640")
          && attribute($0, kAXEnabledAttribute) as? Bool == true
      }
      return found != nil
    }
    if let item = found {
      let label = name(item)
      return press(item) ? label : nil
    }
    key(53)
  }
  return nil
}

// MARK: The question

func windows() -> [AXUIElement] {
  guard let running = running() else { return [] }
  return attribute(AXUIElementCreateApplication(running.processIdentifier), kAXWindowsAttribute)
    as? [AXUIElement] ?? []
}

func button(_ label: String) -> AXUIElement? {
  var rest = windows()
  while let element = rest.popLast() {
    if name(element) == label { return element }
    rest += children(element)
  }
  return nil
}

/// A key goes to the application in front, so it is sent when the question is.
func pressEscapeInTheQuestion() {
  _ = waitFor(5) { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == identifier }
  wait(0.5)
  key(53)
}

func start() {
  run("/usr/bin/open", ["/Applications/glowknob.app"])
  _ = waitFor(20) { statusItem() != nil }
  wait(1)
}

func helpers() -> String { run("/usr/bin/pgrep", ["-f", "glowknob try"]) }

// MARK: A long time

func measure() -> (megabytes: Double, seconds: Double) {
  guard let process = running()?.processIdentifier else { return (0, 0) }
  var usage = rusage_info_v4()
  withUnsafeMutablePointer(to: &usage) { pointer in
    _ = pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
      proc_pid_rusage(process, RUSAGE_INFO_V4, $0)
    }
  }
  var base = mach_timebase_info()
  mach_timebase_info(&base)
  let ticks = Double(usage.ri_user_time + usage.ri_system_time)
  return (
    Double(usage.ri_phys_footprint) / 1_048_576,
    ticks * Double(base.numer) / Double(base.denom) / 1e9
  )
}

if out.lastPathComponent == "soak" {
  let length = Double(CommandLine.arguments[2]) ?? 0
  let start = Date()
  let begin = measure()
  var warm = begin
  var turn = 0
  while Date().timeIntervalSince(start) < length {
    turn += 1
    slide(to: Double.random(in: 0...1))
    key(53)
    if turn % 10 == 0 {
      if openMenu() { _ = press(menuItems().first { isNamed($0, "Settings…") }) }
      wait(0.5)
    }
    if turn % 25 == 0 {
      _ = chooseAnother()
      if waitFor(10, { button("Go Back") != nil }) != nil { _ = press(button("Go Back")) }
      wait(2)
    }
    if turn % 20 == 0 {
      let now = measure()
      let seconds = Date().timeIntervalSince(start)
      if seconds < length / 5 { warm = now }
      print("\(Int(seconds)) s: \(now.megabytes) MB, \(now.seconds) s of the processor")
    }
  }
  let end = measure()
  let share = (end.seconds - begin.seconds) / length * 100
  check(
    "memory stays flat", end.megabytes - warm.megabytes < 8 && end.megabytes > 0,
    "\(warm.megabytes) MB, \(end.megabytes) MB, \(share)% of a core, \(turn) turns")
  exit(failures == 0 ? 0 : 1)
}

// MARK: The tests

guard waitFor(20, { statusItem() != nil }) != nil else {
  print("FAIL there is no symbol in the menu bar")
  exit(1)
}
wait(1)
let before = shown()
print("     at the start: \(before)")
picture("bar")

check("the menu opens", openMenu())
wait(0.5)
picture("menu")
print("     \(menuItems().map(name))")
print("     \(choices().map(name))")
key(53)

func trial(_ title: String, _ answer: () -> Void) -> String? {
  guard let label = chooseAnother() else {
    check("\(title): a size is chosen", false)
    return nil
  }
  check(
    "\(title): it asks about \(label)", waitFor(10) { button("Keep") != nil } != nil,
    "\(windows().map(name)) \(helpers().split(separator: "\n").count) helpers, now \(shown())")
  check("\(title): the display changed", shown() != before, shown())
  answer()
  return label
}

_ = trial("go back") {
  wait(0.5)
  picture("question")
  check("Go Back is pressed", press(button("Go Back")))
}
check("Go Back puts it back", waitFor(10) { shown() == before } != nil, shown())
check("the question is gone", waitFor(5) { button("Keep") == nil } != nil)

_ = trial("escape") { pressEscapeInTheQuestion() }
check("Escape puts it back", waitFor(10) { shown() == before } != nil, shown())

_ = trial("no answer") {}
let time = waitFor(25) { shown() == before }
check(
  "no answer puts it back after 15 seconds", time.map { 12...18 ~= $0 } ?? false,
  "\(time ?? 0) s")

_ = trial("a killed application") {
  if let running = running() { kill(running.processIdentifier, SIGKILL) }
}
check(
  "a killed application puts it back", waitFor(10) { shown() == before } != nil, shown())
check("and leaves no process", waitFor(5) { helpers().isEmpty } != nil, helpers())
start()

_ = trial("a killed process") { run("/usr/bin/pkill", ["-9", "-f", "glowknob try"]) }
check("a killed process puts it back", waitFor(10) { shown() == before } != nil, shown())
check("the menu says so", openMenu())
check(
  "in words", menuItems().contains { name($0) == "Could not change, nothing was kept" },
  "\(menuItems().map(name))")
picture("problem")
key(53)

_ = trial("a stopped application") {
  if let running = running() { kill(running.processIdentifier, SIGSTOP) }
}
let stopped = waitFor(25) { shown() == before }
check(
  "an application that hangs does not keep the mode", stopped != nil, "\(stopped ?? 0) s")
if let running = running() { kill(running.processIdentifier, SIGCONT) }
wait(2)

_ = trial("both are killed") { run("/usr/bin/pkill", ["-9", "-x", "glowknob"]) }
check("nothing is left of two that are killed", waitFor(10) { shown() == before } != nil, shown())
start()

if trial("keep", { check("Keep is pressed", press(button("Keep"))) }) != nil {
  wait(3)
  let kept = shown()
  check("Keep keeps it", kept != before, kept)
  if let running = running() { kill(running.processIdentifier, SIGKILL) }
  wait(2)
  check("also after the end of the application", shown() == kept, shown())
  start()
}

/// Chooses the size that was there at the start, and keeps it.
func restore() {
  let parts = before.split(whereSeparator: { "x/@".contains($0) }).compactMap { Int($0) }
  guard openMenu(), parts.count == 4 else { return }
  let label = "\(parts[0]) × \(parts[1])"
  let same = choices().filter { isNamed($0, label) }
  // The sharp one is the first of two with the same name.
  guard press(parts[2] > parts[0] ? same.first : same.last) else { return }
  _ = waitFor(10) { button("Keep") != nil }
  _ = press(button("Keep"))
  _ = waitFor(10) { shown() == before }
}
restore()
check("the first size is chosen again", shown() == before, shown())

// MARK: Light

func quit() {
  running()?.terminate()
  _ = waitFor(10) { running() == nil }
}

/// Starts the application again with these preferences.
func restart(_ preferences: [String: Data] = [:], switches: [String] = []) {
  if let running = running() { kill(running.processIdentifier, SIGKILL) }
  _ = waitFor(10) { running() == nil }
  run("/usr/bin/defaults", ["delete", identifier])
  for (key, value) in preferences {
    let digits = value.map { String(format: "%02x", $0) }.joined()
    run("/usr/bin/defaults", ["write", identifier, key, "-data", digits])
  }
  for key in switches { run("/usr/bin/defaults", ["write", identifier, key, "-bool", "YES"]) }
  start()
}

func slider() -> AXUIElement? {
  var rest = menuItems()
  while !rest.isEmpty {
    let element = rest.removeFirst()
    if attribute(element, kAXRoleAttribute) as? String == kAXSliderRole { return element }
    rest += children(element)
  }
  return nil
}

/// Presses on the slider with the mouse, this far along it.
func slide(to share: Double) {
  guard openMenu(), let slider = slider(), let value = attribute(slider, "AXFrame") else {
    return check("there is a slider", false, "\(menuItems().map(name))")
  }
  var area = CGRect.zero
  AXValueGetValue(unsafeDowncast(value, to: AXValue.self), .cgRect, &area)
  let point = CGPoint(x: area.minX + 2 + (area.width - 4) * share, y: area.midY)
  for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
    CGEvent(
      mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?
      .post(tap: .cghidEventTap)
    wait(0.1)
  }
  wait(0.5)
}

restart()
check("the light is untouched at the start", light() == 100, "\(light())")
slide(to: 0)
picture("dark")
check("the lowest place can still be seen", 14...16 ~= light(), "\(light())")
key(53)
quit()
check("quitting gives the light back", waitFor(5) { light() == 100 } != nil, "\(light())")
start()
check("it is as dark as it was after a new start", 14...16 ~= light(), "\(light())")
_ = trial("a change of size") {
  check(
    "the new size is as dark", waitFor(5) { 14...16 ~= light() } != nil, "\(light())")
  pressEscapeInTheQuestion()
}
check(
  "and the old one again", waitFor(10) { shown() == before && 14...16 ~= light() } != nil,
  "\(shown()) \(light())")
if let running = running() { kill(running.processIdentifier, SIGKILL) }
check(
  "a killed application gives the light back", waitFor(5) { light() == 100 } != nil, "\(light())")

// MARK: The keyboard in the menu

restart()
check("the light is full before the arrow keys", light() == 100, "\(light())")
/// Ways to reach the slider with the keyboard, tried in turn. Which one works is printed.
let routes: [(String, [Int])] = [
  ("down, then left", [125] + Array(repeating: 123, count: 12)),
  ("tab, then down", [48] + Array(repeating: 125, count: 12)),
  ("tab, then right", [48] + Array(repeating: 124, count: 12)),
  ("tab, then left", [48] + Array(repeating: 123, count: 12)),
]
var worked: String?
for (name, codes) in routes where worked == nil {
  restart()
  guard openMenu() else { continue }
  for code in codes { key(code) }
  if waitFor(2, { light() < 100 }) != nil { worked = name }
  key(53)
}
print("     the keyboard route: \(worked ?? "none")")
check("the arrow keys move the slider", worked != nil)
restart()
if openMenu() {
  key(48)
  wait(0.5)
  picture("chosen")
  key(53)
}

// MARK: The way back without seeing

func dark() {
  restart()
  slide(to: 0)
  check("it is dark", 14...16 ~= light(), "\(light())")
  key(53)
}

dark()
if let running = running() { kill(running.processIdentifier, SIGTERM) }
let endedAfter = waitFor(5) { light() == 100 && running() == nil }
check(
  "a signal to end gives the light back at once", endedAfter.map { $0 < 2.5 } ?? false,
  "\(endedAfter ?? 99) s")
start()
check("and it is as dark as it was, because that end was meant", 14...16 ~= light(), "\(light())")

if let running = running() { kill(running.processIdentifier, SIGKILL) }
check("a kill gives the light back", waitFor(5) { light() == 100 } != nil, "\(light())")
start()
check("and nothing makes it dark again", light() == 100, "\(light())")

/// Runs `--reset` and says how it ended.
func resetStatus() throws -> Int32 {
  let reset = Process()
  reset.executableURL = URL(filePath: program)
  reset.arguments = ["--reset"]
  reset.standardOutput = FileHandle.nullDevice
  try reset.run()
  reset.waitUntilExit()
  return reset.terminationStatus
}

dark()
let reset = try resetStatus()
check("--reset ends with 0", reset == 0, "\(reset)")
check("--reset ends the application", waitFor(5) { running() == nil } != nil)
check("--reset gives the light back", light() == 100, "\(light())")
check(
  "--reset forgets the darkness",
  run("/usr/bin/defaults", ["read", identifier, "light"]).isEmpty)
start()
check("and it stays light", light() == 100, "\(light())")

dark()
let frozen = running()?.processIdentifier ?? 0
kill(frozen, SIGSTOP)
wait(1)
let hung = try resetStatus()
check("--reset ends with 0 for an application that hangs", hung == 0, "\(hung)")
check("the application that hangs is gone", kill(frozen, 0) != 0 && errno == ESRCH)
check("the light is back", light() == 100, "\(light())")
start()

// MARK: Keys

let keyboard = run("/usr/bin/hidutil", ["property", "--get", "UserKeyMapping"])
let down = Data(#"{"keyCode":125,"modifiers":3}"#.utf8)
restart(["shortcut.darker": down], switches: ["usesKeyboardKeys"])

func press(_ code: CGKeyCode, _ flags: CGEventFlags) {
  for isDown in [true, false] {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: isDown)
    event?.flags = flags
    event?.post(tap: .cghidEventTap)
    wait(0.05)
  }
}

press(125, [.maskControl, .maskAlternate, .maskSecondaryFn, .maskNumericPad])
check("a shortcut makes it darker", waitFor(3) { light() < 100 } != nil, "\(light())")
picture("indicator")

/// The key as the keyboard sends it.
func pressMedia(_ key: Int) {
  for state in [0xa, 0xb] {
    NSEvent.otherEvent(
      with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state << 8)),
      timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: key << 16 | state << 8,
      data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
    wait(0.05)
  }
}

let above = light()
pressMedia(3)
check("the brightness key does too", waitFor(3) { light() < above } != nil, "\(above) \(light())")
let below = light()
pressMedia(2)
check("and the other one the opposite", waitFor(3) { light() > below } != nil, "\(light())")
check(
  "the keyboard is as it was",
  run("/usr/bin/hidutil", ["property", "--get", "UserKeyMapping"]) == keyboard, keyboard)
check("the settings open", openMenu() && press(menuItems().first { isNamed($0, "Settings…") }))
wait(1)
picture("settings")

// MARK: Two displays

restart()
let second = Process()
let number = Pipe()
second.executableURL = out.deletingLastPathComponent().appending(path: "second")
second.standardOutput = number
try? second.run()
if waitFor(10, { displays().count == 2 }) == nil {
  print("     there is no second display here, so nothing about two was tried")
} else {
  wait(3)
  func places() -> [String] { displays().map(\.place) }
  func choose(_ label: String) -> Bool {
    guard openMenu(),
      let menu = menuItems().first(where: { isNamed($0, "Arrangement") }).flatMap({
        children($0).first
      })
    else { return false }
    let isDone = press(children(menu).first { isNamed($0, label) })
    wait(1)
    return isDone
  }
  func move(_ x: Int, _ y: Int) {
    guard let last = displays().last, let id = UInt32(last.id) else { return }
    let changes = #"{"changes":[{"display":\#(id),"place":{"x":\#(x),"y":\#(y)}}]}"#
    run(program, ["try", changes])
  }
  func isBlack(_ display: Shown) -> Bool {
    let windows =
      CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
    let corner = display.place.split(separator: ",").compactMap { Double($0) }
    return windows.contains { window in
      let area = (window[kCGWindowBounds as String] as? [String: Double]) ?? [:]
      return window[kCGWindowOwnerName as String] as? String == "glowknob"
        && area["X"] == corner.first && area["Y"] == corner.last && area["Width"] ?? 0 >= 1000
    }
  }
  func blacken() -> Bool {
    openMenu() && press(menuItems().last { isNamed($0, "Black") })
  }
  if let last = displays().last {
    check("the second display is made black", blacken())
    check("it is", waitFor(3) { isBlack(last) } != nil)
    check("the first one is not", !isBlack(displays()[0]))
    check("the menu does not offer the first one", openMenu())
    check(
      "too",
      menuItems().first { isNamed($0, "Black") }.map {
        attribute($0, kAXEnabledAttribute) as? Bool == false
      } ?? false)
    key(53)
    let bounds = CGDisplayBounds(UInt32(last.id) ?? 0)
    for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
      CGEvent(
        mouseEventSource: nil, mouseType: type,
        mouseCursorPosition: CGPoint(x: bounds.midX, y: bounds.midY), mouseButton: .left)?
        .post(tap: .cghidEventTap)
      wait(0.1)
    }
    check("a click ends it", waitFor(3) { !isBlack(last) } != nil)
    check("it is made black again", blacken() && waitFor(3) { isBlack(last) } != nil)
    if let running = running() { kill(running.processIdentifier, SIGKILL) }
    check("a killed application leaves no black", waitFor(3) { !isBlack(last) } != nil)
    start()
    check("it is made black once more", blacken() && waitFor(3) { isBlack(last) } != nil)
    let stuck = running()?.processIdentifier ?? 0
    kill(stuck, SIGSTOP)
    wait(1)
    check("a black display cannot be clicked away while it hangs", isBlack(last))
    let freed = try resetStatus()
    check("--reset ends with 0 for black", freed == 0, "\(freed)")
    check("--reset ends the black", waitFor(5) { !isBlack(last) } != nil)
    start()
  }
  check("both displays are in the menu", openMenu())
  picture("two")
  check(
    "with a slider each", menuItems().filter { isNamed($0, "Resolution") }.count == 2,
    "\(menuItems().map(name))")
  key(53)
  let first = places()
  check("the arrangement is saved", choose("Save"))
  move(0, -1080)
  let moved = places()
  check("a display is moved", moved != first, "\(moved)")
  check("it is put back", choose("Put Back"))
  check("where it was", waitFor(10) { places() == first } != nil, "\(places())")
  check("without a question", button("Keep") == nil)
  check("it is done by itself", choose("Put Back When Connected"))
}
second.terminate()
restart()

for words in [["--version"], ["--help"], ["--what"], ["try", "1"]] {
  let process = Process()
  process.executableURL = URL(filePath: program)
  process.arguments = words
  try process.run()
  process.waitUntilExit()
  let expected: Int32 = words[0] == "--version" || words[0] == "--help" ? 0 : 2
  check("\(words) ends with \(expected)", process.terminationStatus == expected)
}

print(failures == 0 ? "all right" : "\(failures) wrong")
exit(failures == 0 ? 0 : 1)
