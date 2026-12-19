import SwiftUI

struct Location: Identifiable {
  var i: Int, j: Int, r: Rule
  var id: UUID { r.id }
}
extension Desk {
  func changeStatus(_ status: String, at loc: Location) {
    guard editing else { return }
    if book.setStatus(status, ruleID: loc.id, guideIndex: loc.i, ruleIndex: loc.j) {
      dirty = true
    }
  }
}
struct ContentView: View {
  @Bindable var d: Desk
  @State private var catalog: Catalog?
  @State private var showGuide = false
  @State private var bulk = false
  @State private var order = ""
  @State private var asset = false
  var rows: [Location] {
    let result = d.active.guides.enumerated().flatMap { i, g -> [Location] in
      guard d.selection == nil || d.selection == g.id else { return [] }
      return g.rules.enumerated().compactMap { j, r in
        r.matches(d.query, d.level, d.state) ? Location(i: i, j: j, r: r) : nil
      }
    }
    guard !order.isEmpty else { return result }
    return result.sorted {
      $0.r.fields.str(order).localizedStandardCompare($1.r.fields.str(order)) == .orderedAscending
    }
  }
  var body: some View {
    let filtered = rows
    NavigationSplitView {
      List {
        Section("Workspace") {
          nav("Rule Library", "books.vertical", false, nil, d.library.count)
          if !d.book.guides.isEmpty {
            nav(
              d.book.host.isEmpty ? "Checklist" : d.book.host, "checklist", true, nil, d.book.count)
            if !d.editing {
              let summary = StatusSummary(d.book)
              ProgressView(
                "\(summary.reviewed) of \(summary.total) reviewed", value: Double(summary.reviewed),
                total: Double(max(1, summary.total))
              ).font(.caption).padding(.vertical, 5)
            }
            Button("Edit Asset…") { asset = true }
          }
        }
        if d.editing {
          Section(d.selection == nil ? "Checklist status" : "Selected STIG status") {
            StatusChart(summary: StatusSummary(d.book, guideID: d.selection), filter: $d.state)
          }
        }
        Section("STIGs") {
          ForEach(d.active.guides) { g in
            nav(g.name, "doc.text", d.editing, g.id, g.rules.count, revision(g))
              .contextMenu {
                if !d.editing {
                  Button("Remove from Library", role: .destructive) {
                    if d.alert("Remove from library?", g.name, "Remove") {
                      d.attempt {
                        var b = d.library
                        b.guides.removeAll { $0.id == g.id }
                        try d.persist(b)
                        d.choose(false)
                      }
                    }
                  }
                }
              }
          }
        }
      }.listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 185, ideal: 225)
        .safeAreaInset(edge: .bottom) {
          Text(d.feedback).font(.caption).foregroundStyle(.secondary).padding()
        }
    } content: {
      VStack(spacing: 0) {
        HStack {
          filter("Severity", $d.level, severities)
          if d.editing { filter("Status", $d.state, statuses) }
          Spacer()
          Menu {
            Picker("Order", selection: $order) {
              Text("Source order").tag("")
              Text("Group ID").tag("group_id")
              Text("Rule ID").tag("rule_id")
              Text("STIG ID").tag("rule_version")
              Text("Title").tag("rule_title")
            }
          } label: {
            Image(systemName: "arrow.up.arrow.down")
          }.menuStyle(.borderlessButton).fixedSize().help("Sort rules")
          Text("\(filtered.count)").monospacedDigit().foregroundStyle(.secondary)
        }.padding(10)
        Divider()
        List(filtered, selection: $d.focus) { loc in
          let r = loc.r
          if d.editing {
            ChecklistRuleRow(rule: r) { status in
              d.changeStatus(status, at: loc)
            }.tag(r.id)
          } else {
            VStack(alignment: .leading, spacing: 6) {
              HStack {
                Circle().fill(color(r.severity)).frame(width: 8, height: 8)
                Text(r.group).font(.system(.callout, design: .monospaced).bold())
                Spacer()
                Text(label(r.severity)).font(.caption)
              }
              Text(r.fields.str("rule_title")).lineLimit(3)
              Text(r.fields.str("rule_version")).font(.caption).foregroundStyle(.secondary)
            }.padding(.vertical, 6).tag(r.id)
          }
        }.overlay { if filtered.isEmpty { Text("No matching rules").foregroundStyle(.secondary) } }
      }.searchable(text: $d.query, placement: .automatic, prompt: "Search rules, IDs, check or fix")
        .navigationSplitViewColumnWidth(min: 295, ideal: 355)
    } detail: {
      if let loc = filtered.first(where: { $0.id == d.focus }) ?? filtered.first {
        RulePane(d: d, loc: loc).id(loc.id)
      } else if d.editing {
        ContentUnavailableView {
          Label("No matching rules", systemImage: "line.3.horizontal.decrease.circle")
        } actions: {
          Button("Clear Filters") { d.choose(true, d.selection) }
        }
      } else {
        ContentUnavailableView {
          Label("STIG Library", systemImage: "books.vertical")
        } description: {
          Text("Import manual XCCDF or ZIP files, or open a saved checklist.")
        } actions: {
          Button("Import STIGs…", action: d.load).buttonStyle(.borderedProminent)
          Button("Open Checklist…", action: d.openBook)
        }
      }
    }.frame(minWidth: 970, minHeight: 620)
      .navigationTitle(
        d.editing ? d.book.fields.str("title") + (d.dirty ? " • Edited" : "") : "Rule Library"
      )
      .toolbar {
        if !d.editing && !filtered.isEmpty {
          Menu("Library reports", systemImage: "square.and.arrow.up") {
            Button("Print-ready HTML…") { report(filtered, true) }
            Button("Rule CSV…") { report(filtered, false) }
          }
        }
        Button("Applicability Guide", systemImage: "safari") {
          d.attempt {
            catalog = try Catalog(Bundle.main.resourceURL ?? Bundle.main.bundleURL)
            showGuide = true
          }
        }
        Button("Import STIGs", systemImage: "square.and.arrow.down", action: d.load)
        Button("New Checklist", systemImage: "plus.rectangle.on.rectangle", action: d.newBook)
        Button("Open", systemImage: "folder", action: d.openBook)
        if d.editing {
          Button("Bulk Edit", systemImage: "pencil.and.list.clipboard") { bulk = true }.disabled(
            filtered.isEmpty)
          Menu("Update", systemImage: "arrow.triangle.2.circlepath") {
            Button("Import XCCDF Results…") { d.review(true) }
            Button("Import Viewer CSV…") {
              if let url = d.pick().first {
                d.attempt { d.apply(try Preview.csv(Data(contentsOf: url), into: d.book)) }
              }
            }
            Button("Merge Checklist…") { d.review(false) }
            Menu("Migrate to Library Revision") {
              ForEach(d.library.guides) { g in
                Button(g.name + " • " + revision(g)) {
                  d.attempt { d.apply(try Preview.migrate(g, into: d.book)) }
                }
              }
            }
          }
          Button("Save", systemImage: "square.and.arrow.down.on.square", action: d.save)
          Menu("Export", systemImage: "square.and.arrow.up") {
            Button("Printable HTML • Filtered…") { report(filtered, true) }
            Button("Viewer CSV • Filtered…") { report(filtered, false) }
            Button("Viewer CSV • All…") { report(nil, false) }
            Divider()
            Button("Validated CKLB 1.0…", action: d.strict)
            Button("Legacy CKL…") {
              d.attempt {
                let (data, notes) = try d.book.legacy()
                if d.alert("Export CKL?", notes.joined(separator: "\n"), "Export") {
                  _ = try d.write(data, d.book.host + ".ckl")
                }
              }
            }
          }
        }
      }
      .sheet(isPresented: $showGuide) {
        if let catalog { ApplicabilityView(d: d, catalog: catalog) }
      }
      .sheet(isPresented: $d.assetSheet) { AssetForm(d: d, b: Book(), creating: true) }
      .sheet(isPresented: $bulk) { Bulk(d: d, ids: Set(filtered.map(\.id))) }
      .sheet(isPresented: $asset) { AssetForm(d: d, b: d.book, creating: false) }
  }
  func report(_ rows: [Location]?, _ html: Bool) {
    var b = d.active
    if !d.editing { b.fields["title"] = "Rule Library" }
    if let rows {
      let ids = Set(rows.map(\.id))
      for i in b.guides.indices { b.guides[i].rules.removeAll { !ids.contains($0.id) } }
    }
    if d.alert(
      "Export report • " + String(b.count) + " rules",
      html
        ? "Print the HTML in a browser. Reports omit checklist metadata."
        : "CSV includes review fields, five target fields and selected rule text. Other fields are omitted. Import as text in spreadsheet software to avoid formula interpretation.",
      "Export")
    {
      d.attempt {
        _ = try d.write(
          html ? b.html() : b.csv(), (b.host.isEmpty ? "Rules" : b.host) + (html ? ".html" : ".csv")
        )
      }
    }
  }
  func filter(_ title: String, _ binding: Binding<String>, _ options: [String]) -> some View {
    Picker(title, selection: binding) {
      Text(title).tag("")
      ForEach(options, id: \.self) { Text(label($0)).tag($0) }
    }.labelsHidden().fixedSize()
  }
  func nav(
    _ name: String, _ icon: String, _ edit: Bool, _ guide: UUID?, _ n: Int, _ info: String = ""
  ) -> some View {
    Button {
      d.choose(edit, guide)
    } label: {
      HStack(alignment: .top) {
        Image(systemName: icon).foregroundStyle(Color.accentColor)
        VStack(alignment: .leading) {
          Text(name).lineLimit(3)
          if !info.isEmpty { Text(info).font(.caption).foregroundStyle(.secondary) }
        }
        Spacer()
        Text("\(n)").foregroundStyle(.secondary).font(.caption)
      }.padding(6).contentShape(Rectangle())
        .background(
          d.editing == edit && d.selection == guide ? Color.accentColor.opacity(0.17) : .clear,
          in: RoundedRectangle(cornerRadius: 7))
    }.buttonStyle(.plain)
  }
}
struct RulePane: View {
  let d: Desk, loc: Location
  func field(_ key: String) -> Binding<String> {
    Binding(
      get: {
        guard d.book.guides.indices.contains(loc.i),
          d.book.guides[loc.i].rules.indices.contains(loc.j)
        else { return "" }
        let r = d.book.guides[loc.i].rules[loc.j]
        return key == "status" ? r.status : r.fields.str(key)
      },
      set: { value in
        if key == "status" {
          d.changeStatus(value, at: loc)
          return
        }
        guard d.editing, let i = d.book.guides.indices.first(where: { $0 == loc.i }),
          d.book.guides[i].rules.indices.contains(loc.j), d.book.guides[i].rules[loc.j].id == loc.id
        else { return }
        d.book.guides[i].rules[loc.j].fields[key] = value
        d.dirty = true
      })
  }
  var body: some View {
    let r = loc.r
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        HStack {
          Text(label(r.severity)).bold().foregroundStyle(color(r.severity))
          Text(r.group + "  /  " + r.key).font(.system(.callout, design: .monospaced))
        }
        Text(r.fields.str("rule_title")).font(.title2.bold())
        if !r.fields.obj("overrides").obj("severity").isEmpty {
          Text("Severity override • " + r.fields.obj("overrides").obj("severity").str("reason"))
            .foregroundStyle(.secondary)
        }
        Text(d.active.guides[loc.i].name + "  •  " + r.fields.str("rule_version")).foregroundStyle(
          .secondary)
        if d.editing {
          VStack(alignment: .leading, spacing: 10) {
            Picker("Status", selection: field("status")) {
              ForEach(statuses, id: \.self) { Text(label($0)).tag($0) }
            }
            ForEach(["finding_details", "comments"], id: \.self) { key in
              Text(label(key)).font(.headline)
              ReviewTextEditor(title: label(key), text: field(key))
            }
          }.padding().background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
        }
        ForEach(
          ["check_content", "fix_text", "discussion", "mitigations", "responsibility"], id: \.self
        ) { key in
          if !r.fields.str(key).isEmpty {
            Divider()
            Text(label(key)).font(.headline)
            Text(r.fields.str(key)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
          }
        }
        Text((r.fields["ccis"] as? [String] ?? []).joined(separator: " • ")).foregroundStyle(
          .secondary)
      }.frame(maxWidth: .infinity, alignment: .leading).padding(24).textSelection(.enabled)
    }
  }
}
struct AssetForm: View {
  @Bindable var d: Desk
  @State var b: Book
  let creating: Bool
  @Environment(\.dismiss) var dismiss
  var body: some View {
    VStack(alignment: .leading) {
      Text(creating ? "New Checklist" : "Asset Details").font(.title2.bold())
      Form {
        TextField(
          "Title", text: Binding(get: { b.fields.str("title") }, set: { b.fields["title"] = $0 }))
        ForEach(
          [
            "host_name", "target_type", "role", "ip_address", "mac_address", "fqdn",
            "technology_area", "comments", "web_db_site", "web_db_instance",
          ], id: \.self
        ) { key in
          TextField(
            label(key),
            text: Binding(
              get: { b.fields.obj("target_data").str(key) },
              set: { v in
                var target = b.fields.obj("target_data")
                target[key] = v
                b.fields["target_data"] = target
              }))
        }
        Toggle(
          "Web or database",
          isOn: Binding(
            get: { b.fields.obj("target_data")["is_web_database"] as? Bool ?? false },
            set: { v in
              var t = b.fields.obj("target_data")
              t["is_web_database"] = v
              b.fields["target_data"] = t
            }))
      }
      if creating {
        Text("Include STIGs • Select one revision per benchmark").font(.headline)
        List(d.library.guides) { g in
          Toggle(
            g.name + " • " + revision(g),
            isOn: Binding(
              get: { d.selected.contains(g.id) },
              set: { on in
                if on { d.selected.insert(g.id) } else { d.selected.remove(g.id) }
              }))
        }.frame(height: 125)
      }
      HStack {
        Spacer()
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        Button(creating ? "Create" : "Apply") {
          if creating {
            b.guides = d.library.guides.filter { d.selected.contains($0.id) }
            if b.fields.str("title") == "Untitled" { b.fields["title"] = b.host }
          }
          d.book = b
          d.choose(true)
          d.dirty = true
          dismiss()
        }.keyboardShortcut(.defaultAction).disabled(
          b.host.trimmingCharacters(in: .whitespaces).isEmpty
            || (creating
              && (d.selected.isEmpty
                || Set(d.library.guides.filter { d.selected.contains($0.id) }.map(\.key)).count
                  != d.selected.count))
        )
      }
    }.frame(width: 520).padding(24)
  }
}
