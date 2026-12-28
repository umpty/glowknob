import AppKit
import GlowknobCore
package import SwiftUI

package struct SettingsView: View {
  @State private var model: SettingsModel

  package init(model: SettingsModel) { self.model = model }

  package var body: some View {
    VStack(spacing: Theme.Space.wide) {
      SettingsSection {
        SettingsRow("Open at login", problem: model.loginProblem) {
          switchControl(
            "Open at login", Binding(get: { model.opensAtLogin }, set: model.setOpensAtLogin))
        }
      }
      SettingsSection("Keys") {
        SettingsRow("Brightness and volume keys", problem: model.keyboardProblem) {
          switchControl(
            "Brightness and volume keys",
            Binding(
              get: { model.preferences.usesKeyboardKeys }, set: model.setUsesKeyboardKeys))
        }
        ForEach(KeyAction.allCases, id: \.self) { action in
          SettingsRow(action.name, problem: model.problem(of: action)) {
            ShortcutField(model: model, action: action)
              .frame(width: Theme.Size.fieldWidth, height: Theme.Size.control)
          }
        }
      }
    }
    .padding(Theme.Space.large)
    .frame(width: Theme.Size.settingsWidth)
    .fixedSize(horizontal: false, vertical: true)
  }

  private func switchControl(_ label: String, _ isOn: Binding<Bool>) -> some View {
    Toggle(label, isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
  }
}

/// Rows that belong together on one plate, with a line between them.
private struct SettingsSection<Rows: View>: View {
  private let title: String?
  private let rows: Rows

  init(_ title: String? = nil, @ViewBuilder rows: () -> Rows) {
    self.title = title
    self.rows = rows()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Theme.Space.small) {
      if let title {
        Text(title).font(.system(size: Theme.Text.body, weight: .semibold))
          .padding(.leading, Theme.Space.medium).accessibilityAddTraits(.isHeader)
      }
      VStack(spacing: 0) {
        Group(subviews: rows) { rows in
          ForEach(rows) { row in
            row
            if row.id != rows.last?.id { Divider().padding(.horizontal, Theme.Space.medium) }
          }
        }
      }
      .background(Color(nsColor: Theme.Color.plate), in: .rect(cornerRadius: Theme.Radius.card))
    }
  }
}

/// A name at the left and a control at the right, always of one height unless something is wrong.
private struct SettingsRow<Control: View>: View {
  private let title: String
  private let problem: String?
  private let control: Control

  init(_ title: String, problem: String? = nil, @ViewBuilder control: () -> Control) {
    self.title = title
    self.problem = problem
    self.control = control()
  }

  var body: some View {
    HStack(spacing: Theme.Space.medium) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.system(size: Theme.Text.body))
        if let problem {
          Text(problem).font(.system(size: Theme.Text.note))
            .foregroundStyle(Color(nsColor: Theme.Color.problem)).lineLimit(1)
        }
      }
      Spacer(minLength: 0)
      control
    }
    .padding(.horizontal, Theme.Space.medium)
    .frame(height: problem == nil ? Theme.Size.row : Theme.Size.rowWithNote)
  }
}

@MainActor
package enum SettingsWindow {
  package static func make(_ model: SettingsModel) -> NSWindow {
    let content = NSHostingController(rootView: SettingsView(model: model))
    content.sizingOptions = .preferredContentSize
    let window = NSWindow(contentViewController: content)
    window.styleMask = [.titled, .closable]
    window.title = "Settings"
    window.isReleasedWhenClosed = false
    return window
  }
}
