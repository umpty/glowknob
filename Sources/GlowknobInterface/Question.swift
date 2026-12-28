package import AppKit
package import GlowknobCore

private final class Panel: NSPanel {
  var cancelled: () -> Void = {}
  override func cancelOperation(_ sender: Any?) { cancelled() }
  override var canBecomeKey: Bool { true }
}

/// Asks on the changed display whether it can be seen. Everything but Keep puts it back.
@MainActor
package final class Question: NSObject {
  package let window: NSPanel
  package let display: UInt32
  private let time = NSTextField(labelWithString: "")
  private let answer: (TrialAnswer) -> Void
  private var ticking: Task<Void, Never>?

  package init(_ wish: Wish, on display: UInt32, answer: @escaping (TrialAnswer) -> Void) {
    self.display = display
    let seconds = wish.seconds ?? 0
    self.answer = answer
    let panel = Panel(
      contentRect: .zero, styleMask: [.titled, .fullSizeContentView], backing: .buffered,
      defer: true)
    window = panel
    super.init()
    panel.cancelled = { [weak self] in self?.goBack() }
    let question = NSTextField(labelWithString: Words.question(wish))
    question.font = .systemFont(ofSize: Theme.Text.body, weight: .semibold)
    time.font = .monospacedDigitSystemFont(ofSize: Theme.Text.body, weight: .regular)
    time.textColor = .secondaryLabelColor
    time.stringValue = Words.countdown(seconds)
    let back = button("Go Back", #selector(goBack), "\r")
    let keep = button("Keep", #selector(keepIt), "k")
    keep.keyEquivalentModifierMask = .command
    layOut(question, [keep, back])
    window.title = "glowknob"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.isReleasedWhenClosed = false
    window.level = .modalPanel
    // A panel is hidden while its application is not in front, and macOS decides whether this one may be.
    window.hidesOnDeactivate = false
    window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    window.initialFirstResponder = back
    count(from: seconds)
  }

  private func layOut(_ question: NSView, _ buttons: [NSButton]) {
    let row = NSStackView(views: buttons)
    row.spacing = Theme.Space.small
    row.distribution = .fillEqually
    let column = NSStackView(views: [question, time, row])
    column.orientation = .vertical
    column.spacing = Theme.Space.small
    column.setCustomSpacing(Theme.Space.large, after: time)
    column.edgeInsets = NSEdgeInsets(
      top: Theme.Space.wide, left: Theme.Space.wide, bottom: Theme.Space.wide,
      right: Theme.Space.wide)
    column.widthAnchor.constraint(equalToConstant: Theme.Size.question).isActive = true
    for button in buttons {
      button.widthAnchor.constraint(greaterThanOrEqualToConstant: Theme.Size.button).isActive = true
    }
    window.contentView = column
    window.setContentSize(column.fittingSize)
  }

  private func button(_ title: String, _ action: Selector, _ key: String) -> NSButton {
    let button = NSButton(title: title, target: self, action: action)
    button.keyEquivalent = key
    button.controlSize = .large
    return button
  }

  /// The process that shows the mode has the clock that counts. This one is for the eye.
  private func count(from seconds: Int) {
    let end = ContinuousClock.now + .seconds(seconds)
    ticking = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1))
        let left = (end - ContinuousClock.now) / .seconds(1)
        self?.time.stringValue = Words.countdown(max(0, Int(left.rounded())))
      }
    }
  }

  package func close() {
    ticking?.cancel()
    window.close()
  }

  @objc private func goBack() { answer(.goBack) }
  @objc private func keepIt() { answer(.keep) }
}
