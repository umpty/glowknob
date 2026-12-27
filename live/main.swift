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

// MARK: The display

let display = CGMainDisplayID()

/// Asked in a process of its own, because a program without a run loop may be told the old mode.
func shown() -> String {
  run(out.deletingLastPathComponent().appending(path: "mode").path, [])
}

func modes() -> [CGDisplayMode] {
  let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
  return CGDisplayCopyAllDisplayModes(display, options) as? [CGDisplayMode] ?? []
}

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
  guard openMenu() else { return nil }
  let others = choices().filter { !isMarked($0) }
  guard let item = others.first(where: { !name($0).hasPrefix("640") }) else { return nil }
  let label = name(item)
  return press(item) ? label : nil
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

func start() {
  run("/usr/bin/open", ["/Applications/glowknob.app"])
  _ = waitFor(20) { statusItem() != nil }
  wait(1)
}

func helpers() -> String { run("/usr/bin/pgrep", ["-f", "glowknob try-mode"]) }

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
  check("\(title): it asks about \(label)", waitFor(10) { button("Keep") != nil } != nil)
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

_ = trial("escape") { key(53) }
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

_ = trial("a killed process") { run("/usr/bin/pkill", ["-9", "-f", "glowknob try-mode"]) }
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
let old = modes().first { "\(DisplayText.text($0))" == before }
if let old {
  let wish = [
    "try-mode", "\(display)", "\(old.ioDisplayModeID)", "\(old.width)", "\(old.height)",
    "\(old.pixelWidth)", "\(old.pixelHeight)", "\(old.refreshRate)", "5",
  ]
  let process = Process()
  let words = Pipe()
  process.executableURL = URL(filePath: program)
  process.arguments = wish
  process.standardInput = words
  try process.run()
  try words.fileHandleForWriting.write(contentsOf: Data("keep\n".utf8))
  process.waitUntilExit()
  check("the first mode is back", shown() == before, shown())
}

for words in [["--version"], ["--help"], ["--what"], ["try-mode", "1"]] {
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
