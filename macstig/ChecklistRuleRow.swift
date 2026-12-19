import SwiftUI

struct ChecklistRuleRow: View {
  let rule: Rule
  let setStatus: (String) -> Void

  private func symbol(_ status: String) -> String {
    switch status {
    case "not_a_finding": "checkmark.circle"
    case "not_applicable": "circle.slash"
    case "not_reviewed": "circle"
    case "open": "exclamationmark.circle.fill"
    default: "questionmark.circle"
    }
  }

  private var badgeColor: Color {
    switch rule.status {
    case "not_a_finding": Color(red: 0.13, green: 0.63, blue: 0.37)
    case "not_applicable": Color(white: 0.16)
    case "not_reviewed": Color(white: 0.51)
    case "open": Color(red: 0.83, green: 0.34, blue: 0.24)
    default: .purple
    }
  }

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: symbol(rule.status))
        .font(.system(size: 24, weight: .semibold))
        .symbolRenderingMode(.monochrome)
        .foregroundStyle(.white)
        .frame(width: 42, height: 42)
        .background(badgeColor, in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.white.opacity(0.2)))
        .accessibilityHidden(true)
        .help(label(rule.status) + " • Right-click to change status")
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 5) {
          Text(rule.group).font(.headline)
          Spacer(minLength: 2)
          Text(label(rule.status)).font(.caption)
        }
        Text(rule.fields.str("rule_title")).lineLimit(2)
        HStack(spacing: 5) {
          Circle().fill(color(rule.severity)).frame(width: 7, height: 7)
            .accessibilityLabel(label(rule.severity) + " severity")
          Text(rule.fields.str("rule_version")).lineLimit(1)
        }.font(.caption).foregroundStyle(.secondary)
      }
    }
    .padding(.vertical, 5)
    .frame(maxWidth: .infinity, alignment: .leading)
    .contentShape(Rectangle())
    .contextMenu {
      Section("Set Status") {
        ForEach(["not_a_finding", "not_applicable", "not_reviewed", "open"], id: \.self) { status in
          Button {
            setStatus(status)
          } label: {
            Label(label(status), systemImage: symbol(status))
          }.disabled(status == rule.status)
        }
      }
    }
  }
}

func color(_ s: String) -> Color {
  switch s {
  case "high": .red
  case "medium": .orange
  case "low": .teal
  default: .secondary
  }
}
