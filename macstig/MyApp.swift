import SwiftUI
import UniformTypeIdentifiers

@MainActor final class Delegate: NSObject, NSApplicationDelegate {
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    Desk.shared.canReplace() ? .terminateNow : .terminateCancel
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
@main struct MyApp: App {
  @NSApplicationDelegateAdaptor(Delegate.self) var delegate
  var body: some Scene {
    Window("STIG Library", id: "desk") { ContentView(d: Desk.shared) }
      .defaultSize(width: 1250, height: 810)
      .commands {
        CommandGroup(replacing: .newItem) {
          Button("New Checklist…") { Desk.shared.newBook() }.keyboardShortcut("n")
          Button("Open Checklist…") { Desk.shared.openBook() }.keyboardShortcut("o")
          Button("Import STIGs…") { Desk.shared.load() }.keyboardShortcut("i")
          Button("Save Checklist…") { Desk.shared.save() }.keyboardShortcut("s").disabled(
            Desk.shared.book.guides.isEmpty)
        }
      }
  }
}
@MainActor @Observable final class Desk {
  static let shared = Desk()
  var library = Book()
  var book = Book()
  var editing = false
  var dirty = false
  var selection: UUID?
  var focus: UUID?
  var query = ""
  var level = ""
  var state = ""
  var active: Book { editing ? book : library }
  var assetSheet = false
  var selected = Set<UUID>()
  var feedback = "Local files only"
  var cache: URL { URL.applicationSupportDirectory.appending(path: "macstig/Library.json") }
  init() {
    if FileManager.default.fileExists(atPath: cache.path) {
      do { library = try Book(data: Data(contentsOf: cache), allowEmpty: true) } catch {
        feedback = "Library unreadable • " + error.localizedDescription
      }
    }
  }
  func persist(_ next: Book) throws {
    try FileManager.default.createDirectory(
      at: cache.deletingLastPathComponent(), withIntermediateDirectories: true)
    try next.data().write(to: cache, options: .atomic)
    library = next
  }
  func choose(_ edit: Bool, _ guide: UUID? = nil) {
    editing = edit
    selection = guide
    focus = nil
    query = ""
    state = ""
    level = ""
  }
  func alert(_ title: String, _ details: String, _ action: String? = nil) -> Bool {
    let a = NSAlert()
    a.messageText = title
    if details.count > 350 || details.components(separatedBy: "\n").count > 7 {
      let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 530, height: 310))
      scroll.hasVerticalScroller = true
      let t = NSTextView(frame: scroll.bounds)
      t.isEditable = false
      t.string = details
      t.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
      t.autoresizingMask = [.width]
      t.isVerticallyResizable = true
      scroll.documentView = t
      a.accessoryView = scroll
    } else {
      a.informativeText = details
    }
    a.addButton(withTitle: action ?? "OK")
    if action != nil { a.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}" }
    return a.runModal() == .alertFirstButtonReturn
  }
  func canReplace() -> Bool {
    !dirty || alert("Discard unsaved changes?", book.fields.str("title"), "Discard")
  }
  func attempt(_ body: () throws -> Void) {
    do { try body() } catch { _ = alert("Couldn’t complete operation", error.localizedDescription) }
  }
  func pick(_ multiple: Bool = false) -> [URL] {
    let p = NSOpenPanel()
    p.allowsMultipleSelection = multiple
    return p.runModal() == .OK ? p.urls : []
  }
  func write(_ data: Data, _ name: String) throws -> Bool {
    let p = NSSavePanel()
    p.nameFieldStringValue = name.replacingOccurrences(of: "/", with: "-")
    guard p.runModal() == .OK, let url = p.url else { return false }
    try data.write(to: url, options: .atomic)
    feedback = "Saved " + url.lastPathComponent
    return true
  }
  func load() {
    let urls = pick(true)
    guard !urls.isEmpty else { return }
    attempt {
      var batch = Library()
      for url in urls {
        do {
          try batch.add(Data(contentsOf: url, options: .mappedIfSafe), url.lastPathComponent)
        } catch { batch.notes.append(url.lastPathComponent + " • " + error.localizedDescription) }
      }
      var next = library
      var lines: [String] = []
      for g in batch.guides {
        if next.guides.contains(where: { $0.key == g.key && revision($0) == revision(g) }) {
          batch.notes.append("Already present • " + g.key)
          continue
        }
        next.guides.append(g)
        lines.append("\(g.name) • \(revision(g)) • \(g.rules.count) rules")
      }
      let report =
        (lines + [
          "Only rule text and mapped metadata enter the library. Retain source files for profiles, signatures, links and attachments."
        ] + batch.notes).joined(separator: "\n")
      guard !lines.isEmpty else {
        _ = alert("No new STIGs", report)
        return
      }
      if alert("Add \(lines.count) to library?", report, "Import") {
        try persist(next)
        choose(false)
        feedback = "Imported \(lines.count) STIGs"
      }
    }
  }
  func newBook() {
    guard !library.guides.isEmpty else {
      load()
      return
    }
    guard canReplace() else { return }
    selected = selection.map { [$0] } ?? Set(library.guides.map(\.id))
    if editing { selected = Set(library.guides.map(\.id)) }
    assetSheet = true
  }
  func openBook() {
    guard let url = pick().first else { return }
    attempt {
      let data = try Data(contentsOf: url)
      let b = try Book.open(data, legacy: url.pathExtension.lowercased() == "ckl")
      let lines = b.guides.map { "\($0.name) • \($0.rules.count) rules" }
      guard alert("Open \(b.host) • \(b.count) rules?", lines.joined(separator: "\n"), "Open"),
        canReplace()
      else { return }
      book = b
      choose(true)
      dirty = false
      feedback = url.lastPathComponent
    }
  }
  func save() {
    guard !book.guides.isEmpty else { return }
    attempt {
      let title = book.fields.str("title")
      if try write(book.data(), (title.isEmpty ? "Checklist" : title) + ".cklb") { dirty = false }
    }
  }
  func strict() {
    attempt {
      let (bytes, losses) = try Schema(
        Bundle.main.url(forResource: "schema", withExtension: "json")
      ).export(book)
      let report =
        losses.isEmpty
        ? "No changes required."
        : "Use Save to retain all fields. Export to a separate file.\n"
          + losses.sorted().joined(separator: "\n")
      if alert("CKLB 1.0 validated • \(losses.count) omissions", report, "Export Copy") {
        _ = try write(bytes, book.fields.str("title") + "-strict.cklb")
      }
    }
  }
}
extension Desk {
  func apply(_ p: Preview) {
    let info = p.lines.joined(separator: "\n")
    guard p.applied > 0 else {
      _ = alert("No changes", info)
      return
    }
    if alert("Review \(p.applied) changes", info, "Apply Changes") {
      book = p.book
      choose(true)
      dirty = true
      feedback = "Updated \(p.applied) rules"
    }
  }
  func review(_ scan: Bool) {
    guard let url = pick().first else { return }
    attempt {
      let bytes = try Data(contentsOf: url)
      let dialog = NSAlert()
      dialog.messageText = "Import options"
      dialog.informativeText =
        "Matching notes are replaced unless you choose append. You can review all changes before applying."
      let boxes = [
        "Include other revisions of the same rule ID", "Include target data",
        "Append comments and finding details",
      ].map { NSButton(checkboxWithTitle: $0, target: nil, action: nil) }
      let stack = NSStackView(views: boxes)
      stack.orientation = .vertical
      stack.alignment = .leading
      stack.frame = NSRect(x: 0, y: 0, width: 365, height: 80)
      dialog.accessoryView = stack
      dialog.addButton(withTitle: "Preview")
      dialog.addButton(withTitle: "Cancel")
      guard dialog.runModal() == .alertFirstButtonReturn else { return }
      let options = ImportOptions(
        loose: boxes[0].state == .on, target: boxes[1].state == .on, append: boxes[2].state == .on)
      if scan {
        apply(try Preview.results(bytes, into: book, options: options))
      } else {
        apply(
          Preview.merge(
            try Book.open(bytes, legacy: url.pathExtension.lowercased() == "ckl"), into: book,
            options: options))
      }
    }
  }
}
