import SwiftUI

struct Bulk: View {
  var d: Desk
  var ids: Set<UUID>
  @State var status = ""
  @State var note = ""
  @State var finding = ""
  @State var override = ""
  @State var reason = ""
  @Environment(\.dismiss) var dismiss
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      Text("Edit \(ids.count) filtered rules").font(.title2.bold())
      Form {
        Picker("Status", selection: $status) {
          Text("Unchanged").tag("")
          ForEach(statuses, id: \.self) { Text(label($0)).tag($0) }
        }
        LabeledContent("Append finding") {
          ReviewTextEditor(title: "Append finding", text: $finding, height: 74)
        }
        LabeledContent("Append comment") {
          ReviewTextEditor(title: "Append comment", text: $note, height: 74)
        }
        Picker("Severity override", selection: $override) {
          Text("Unchanged").tag("")
          Text("Remove").tag("remove")
          ForEach(Array(severities.prefix(3)), id: \.self) { Text(label($0)).tag($0) }
        }
        if severities.contains(override) { TextField("Reason", text: $reason) }
      }
      HStack {
        Spacer()
        Button("Cancel") { dismiss() }
        Button("Review…") {
          let p = d.book.bulk(
            ids, status: status, note: note, finding: finding, override: override, reason: reason)
          d.apply(p)
          dismiss()
        }.disabled(
          severities.contains(override) && reason.trimmingCharacters(in: .whitespaces).isEmpty)
      }
    }.frame(width: 450).padding(24)
  }
}
