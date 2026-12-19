import SwiftUI

struct ApplicabilityView: View {
  let d: Desk
  let catalog: Catalog
  @State private var tree = CollectionFile()
  @State private var selected: UUID?
  @State private var draft: Asset?
  @State private var flat = false
  @State private var dirty = false
  @Environment(\.dismiss) var dismiss
  var body: some View {
    let lines = tree.documents(catalog, flat: flat)
    VStack {
      HStack {
        Text("Applicability Guide").font(.title2.bold())
        Spacer()
        Button("New") {
          if discard() {
            tree = CollectionFile()
            selected = nil
            dirty = false
          }
        }
        Button("Open…") { load(false) }
        Button("Merge…") { load(true) }
        Button("Save…") {
          d.attempt {
            if try d.write(JSONEncoder().encode(tree), tree.name + ".json") { dirty = false }
          }
        }
        Button("Done") { if discard() { dismiss() } }.keyboardShortcut(.cancelAction)
      }
      HSplitView {
        VStack(alignment: .leading) {
          TextField(
            "Collection",
            text: Binding(
              get: { tree.name },
              set: {
                tree.name = $0
                dirty = true
              }))
          List(tree.ordered(), selection: $selected) { a in
            VStack(alignment: .leading) {
              Text(a.name).bold()
              Text(catalog.category(a.kind)?.name ?? a.kind).font(.caption).foregroundStyle(
                .secondary)
            }.padding(.leading, CGFloat(tree.path(a).count - 1) * 12)
              .tag(a.id).draggable(a.id.uuidString)
              .dropDestination(for: String.self) { items, _ in move(items.first, a.id) }
          }
          HStack {
            Button("Add Root") { add(nil) }.dropDestination(for: String.self) { items, _ in
              move(items.first, nil)
            }
            Button("Add Child") { add(selected) }.disabled(
              selected == nil || catalog.allowed(tree.node(selected)).isEmpty)
            Button("Edit") { draft = tree.node(selected) }.disabled(selected == nil)
            Button("Remove") { remove() }.disabled(selected == nil)
          }
        }.frame(minWidth: 365).padding(8)
        VStack(alignment: .leading) {
          Picker("Documents", selection: $flat) {
            Text("By asset").tag(false)
            Text("Flat").tag(true)
          }.pickerStyle(.segmented)
          List(lines, id: \.self) { Text($0).textSelection(.enabled) }
          HStack {
            Text("\(lines.count) references").foregroundStyle(.secondary)
            Spacer()
            Button("Text…") { export(lines, false) }
            Button("HTML…") { export(lines, true) }
          }
        }.frame(minWidth: 390).padding(8)
      }
      Text("Viewer 3.8.1 catalog • Direct label mappings only • Local collection JSON").font(
        .caption
      ).foregroundStyle(.secondary)
    }.padding(20).frame(width: 940, height: 605).interactiveDismissDisabled(dirty)
      .sheet(item: $draft) { a in
        AssetEditor(asset: a, types: catalog.allowed(tree.node(a.parent))) { value in
          var copy = tree
          if let i = copy.assets.firstIndex(where: { $0.id == value.id }) {
            copy.assets[i] = value
          } else {
            copy.assets.append(value)
          }
          d.attempt {
            try copy.validate(catalog)
            tree = copy
            selected = value.id
            dirty = true
            draft = nil
          }
        }
      }
  }
  func discard() -> Bool { !dirty || d.alert("Discard unsaved collection?", tree.name, "Discard") }
  func add(_ parent: UUID?) {
    guard let type = catalog.allowed(tree.node(parent)).first else { return }
    draft = Asset(parent: parent, name: "", kind: type.id, label: type.options.first?.id ?? "")
  }
  func move(_ text: String?, _ parent: UUID?) -> Bool {
    guard let i = tree.assets.firstIndex(where: { $0.id.uuidString == text }) else { return false }
    var copy = tree
    copy.assets[i].parent = parent
    d.attempt {
      try copy.validate(catalog)
      tree = copy
      dirty = true
    }
    return true
  }
  func remove() {
    guard let id = selected else { return }
    let ids = Set(tree.ordered(id).map(\.id) + [id])
    if d.alert(
      "Remove \(ids.count) assets?",
      tree.ordered().filter { ids.contains($0.id) }.map(\.name).joined(separator: "\n"), "Remove")
    {
      tree.assets.removeAll { ids.contains($0.id) }
      selected = nil
      dirty = true
    }
  }
  func load(_ merge: Bool) {
    guard let url = d.pick().first else { return }
    d.attempt {
      let data = try Data(contentsOf: url)
      let other = try JSONDecoder().decode(CollectionFile.self, from: data)
      try other.validate(catalog)
      let preview = other.ordered().map { other.path($0).map(\.name).joined(separator: " / ") }
        .joined(separator: "\n")
      guard
        d.alert(
          other.name + " • local collection",
          preview + "\nOnly name, asset IDs, parent links, types and labels are retained.",
          merge ? "Merge" : "Open"), merge || discard()
      else { return }
      tree = merge ? tree.merged(other) : other
      selected = nil
      dirty = merge
    }
  }
  func export(_ lines: [String], _ html: Bool) {
    let bytes =
      html
      ? page(tree.name, lines.map { "<p>" + escapeHTML($0) + "</p>" }.joined())
      : Data(lines.joined(separator: "\n").utf8)
    d.attempt { _ = try d.write(bytes, tree.name + (html ? ".html" : ".txt")) }
  }
}
struct AssetEditor: View {
  @State var asset: Asset
  var types: [Category]
  var save: (Asset) -> Void
  @State private var question: Int?
  @State private var search = ""
  @Environment(\.dismiss) var dismiss
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Asset").font(.title.bold())
      TextField("Name", text: $asset.name)
      if let i = question, types.indices.contains(i) {
        Text("Is this a " + types[i].name + "?").font(.headline)
        Text(types[i].hint)
        HStack {
          Button("Yes") {
            choose(types[i])
            question = nil
          }
          Button("No") { question = i + 1 < types.count ? i + 1 : nil }
          Button("End Guide") { question = nil }
        }
      } else {
        HStack {
          Picker(
            "Type",
            selection: Binding(
              get: { asset.kind },
              set: { id in if let t = types.first(where: { $0.id == id }) { choose(t) } })
          ) {
            ForEach(types) { Text($0.name).tag($0.id) }
          }
          Button("Guide Mode") { question = 0 }
        }
        if let type = types.first(where: { $0.id == asset.kind }) {
          Text(type.hint).foregroundStyle(.secondary)
          if !type.options.isEmpty {
            TextField("Find a label", text: $search)
            List(
              type.options.filter {
                search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
              },
              selection: Binding<String?>(
                get: { asset.label }, set: { if let value = $0 { asset.label = value } })
            ) {
              Text($0.name).tag($0.id)
            }.frame(height: 200)
          }
        }
      }
      HStack {
        Spacer()
        Button("Cancel") { dismiss() }
        Button("Apply") { save(asset) }.disabled(asset.name.isEmpty || question != nil)
      }
    }.padding(24).frame(width: 545)
  }
  func choose(_ t: Category) {
    asset.kind = t.id
    asset.label = t.options.first?.id ?? ""
    search = ""
  }
}
