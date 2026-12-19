import Foundation

struct Category: Identifiable {
  let id: String, name: String, hint: String, children: [String]
  var options: [Option]
}
struct Option: Identifiable {
  let id: String, name: String, documents: [String]
}
struct Catalog {
  var types: [Category] = []
  var titles: [String: String] = [:]
  init(_ folder: URL) throws {
    func load(_ name: String) throws -> XMLElement {
      try xml(Data(contentsOf: folder.appendingPathComponent(name + ".xml")))
    }
    let labels = try load("LabelStore").deep("AssetLabels").flatMap { $0.all("AssetLabel") }
    func flatten(_ node: XMLElement, _ prefix: String) -> [Option] {
      let name = prefix + node.attr("name") + (node.attr("status") == "sunset" ? " (sunset)" : "")
      return [Option(id: node.attr("id"), name: name, documents: node.all("STIG").map(\.value))]
        + node.all("AssetLabel").flatMap { flatten($0, name + " › ") }
    }
    for n in try load("AssetTypeStore").deep("AssetType") {
      let options = labels.filter { $0.attr("id") == n.attr("labelID") }.flatMap { flatten($0, "") }
      types.append(
        Category(
          id: n.attr("id"), name: n.attr("name"), hint: n.read("Description"),
          children: n.all("Contains").map { $0.attr("refID") }, options: options))
    }
    for n in try load("StigCatalog").deep("STIG") {
      titles[n.attr("benchmarkID")] = n.read("TITLE")
    }
    types.sort { $0.name < $1.name }
  }
  func category(_ id: String) -> Category? { types.first { $0.id == id } }
  func allowed(_ parent: Asset?) -> [Category] {
    guard let parent else { return types }
    let ids = category(parent.kind)?.children ?? []
    return types.filter { ids.contains($0.id) }
  }
}
struct Asset: Codable, Identifiable {
  var id = UUID()
  var parent: UUID?
  var name: String
  var kind: String
  var label: String
}
struct CollectionFile: Codable {
  var name = "Asset Collection"
  var assets: [Asset] = []
  func node(_ id: UUID?) -> Asset? { assets.first { $0.id == id } }
  func path(_ asset: Asset) -> [Asset] {
    var list = [asset]
    while let current = list.first, let parent = node(current.parent),
      !list.contains(where: { $0.id == parent.id })
    { list.insert(parent, at: 0) }
    return list
  }
  func ordered(_ parent: UUID? = nil) -> [Asset] {
    assets.filter { $0.parent == parent }.flatMap { [$0] + ordered($0.id) }
  }
  func validate(_ catalog: Catalog) throws {
    guard Set(assets.map(\.id)).count == assets.count else { throw Issue("Duplicate asset IDs") }
    for a in assets {
      let chain = path(a)
      guard chain.count <= 48, chain.first?.parent == nil,
        let type = catalog.allowed(node(a.parent)).first(where: { $0.id == a.kind }),
        type.options.isEmpty ? a.label.isEmpty : type.options.contains(where: { $0.id == a.label })
      else { throw Issue("Invalid parent, depth, type or label • " + a.name) }
    }
  }
  func merged(_ other: CollectionFile) -> CollectionFile {
    var next = self
    var ids: [UUID: UUID] = [:]
    for a in other.assets { ids[a.id] = UUID() }
    for var a in other.assets {
      a.id = ids[a.id] ?? UUID()
      a.parent = a.parent.flatMap { ids[$0] }
      next.assets.append(a)
    }
    return next
  }
  func documents(_ catalog: Catalog, flat: Bool) -> [String] {
    var lines: [String] = []
    for a in ordered() {
      let option = catalog.category(a.kind)?.options.first { $0.id == a.label }
      let prefix = flat ? "" : path(a).map(\.name).joined(separator: " / ") + " • "
      for key in option?.documents ?? [] {
        lines.append(prefix + key + " — " + (catalog.titles[key] ?? "Unresolved catalog reference"))
      }
    }
    return Array(Set(lines)).sorted()
  }
}
