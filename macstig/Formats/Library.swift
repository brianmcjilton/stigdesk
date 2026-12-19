import CArchive
import Foundation

extension XMLElement {
  var kids: [XMLElement] { children?.compactMap { $0 as? XMLElement } ?? [] }
  func all(_ tag: String) -> [XMLElement] { kids.filter { $0.localName == tag } }
  func deep(_ tag: String) -> [XMLElement] { all(tag) + kids.flatMap { $0.deep(tag) } }
  func attr(_ name: String) -> String { attribute(forName: name)?.stringValue ?? "" }
  var value: String { (stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
  func read(_ tag: String) -> String { all(tag).first?.value ?? "" }
}
func xml(_ data: Data) throws -> XMLElement {
  guard data.count <= 64 << 20, let s = String(data: data, encoding: .utf8), !s.contains("\0"),
    !s.contains("<!DOCTYPE"), !s.contains("<!ENTITY"),
    let root = try XMLDocument(
      data: data, options: [.nodeLoadExternalEntitiesNever, .nodePreserveWhitespace]
    ).rootElement()
  else { throw Issue("Expected UTF-8 XML without DTDs (64 MiB limit)") }
  return root
}
func clean(_ id: String) -> String {
  var s = id
  for prefix in [
    "xccdf_mil.disa.stig_benchmark_", "xccdf_mil.disa.stig_group_", "xccdf_mil.disa.stig_rule_",
    "rule_",
  ] where s.hasPrefix(prefix) { s.removeFirst(prefix.count) }
  if s.hasSuffix("_rule") { s.removeLast(5) }
  return s
}
func revision(_ book: Guide) -> String {
  book.fields.str("version").isEmpty
    ? book.fields.str("release_info")
    : "V" + book.fields.str("version") + " • " + book.fields.str("release_info")
}
private let tags = [
  "VulnDiscussion": "discussion", "FalsePositives": "false_positives",
  "FalseNegatives": "false_negatives", "Documentable": "documentable", "Mitigations": "mitigations",
  "PotentialImpacts": "potential_impacts", "ThirdPartyTools": "third_party_tools",
  "MitigationControl": "mitigation_control", "Responsibility": "responsibility",
  "SecurityOverrideGuidance": "security_override_guidance", "IAControls": "ia_controls",
]

struct Library {
  var guides: [Guide] = []
  var notes: [String] = []
  private var budget = 200 << 20
  private var entries = 0
  mutating func add(_ data: Data, _ name: String, depth: Int = 0) throws {
    if name.lowercased().hasSuffix(".zip") {
      guard depth <= 3, let a = archive_read_new() else { throw Issue("Nested archive limit") }
      defer { archive_read_free(a) }
      try data.withUnsafeBytes { buffer in
        guard archive_read_support_format_zip(a) == 0,
          archive_read_open_memory(a, buffer.baseAddress, data.count) == 0
        else { throw Issue("Cannot open ZIP") }
        var entry: OpaquePointer?
        var block = [UInt8](repeating: 0, count: 65536)
        while true {
          let code = archive_read_next_header(a, &entry)
          if code == 1 { break }
          entries += 1
          guard entries <= 5000, code == 0, let path = archive_entry_pathname(entry) else {
            throw Issue("Invalid or oversized ZIP directory")
          }
          let file = String(cString: path)
          guard ["xml", "zip"].contains((file as NSString).pathExtension.lowercased()) else {
            if !file.hasSuffix("/") { notes.append("Skipped attachment • " + file) }
            continue
          }
          var bytes = Data()
          while true {
            let n = archive_read_data(a, &block, 65536)
            if n == 0 { break }
            guard n > 0, n <= budget, bytes.count + n <= 64 << 20 else {
              throw Issue("Corrupt or oversized ZIP entry • " + file)
            }
            budget -= n
            bytes.append(contentsOf: block.prefix(n))
          }
          do { try add(bytes, file, depth: depth + 1) } catch {
            notes.append(file + " • " + error.localizedDescription)
          }
        }
      }
      return
    }
    let b = try xml(data)
    guard b.localName == "Benchmark", b.deep("TestResult").isEmpty, !b.attr("id").isEmpty else {
      throw Issue("Expected a manual XCCDF Benchmark. Import scan results separately.")
    }
    let id = uid()
    let title = b.read("title")
    let key = clean(b.attr("id"))
    let release = b.all("plain-text").first { $0.attr("id") == "release-info" }?.value ?? ""
    var rows: [Rule] = []
    for r in b.deep("Rule") {
      let source = r.attr("id")
      let rid = clean(source)
      guard !rid.isEmpty else { throw Issue("Rule without ID in " + name) }
      var tree: [[String: String]] = []
      var node = r.parent as? XMLElement
      while let g = node, g.localName == "Group" {
        tree.insert(
          ["id": g.attr("id"), "title": g.read("title"), "description": g.read("description")],
          at: 0)
        node = g.parent as? XMLElement
      }
      let gid = tree.last?["id"] ?? rid
      let ids = r.all("ident").map(\.value)
      let check = r.deep("check-content").map(\.value).joined(separator: "\n\n")
      let fix = r.all("fixtext").map(\.value).joined(separator: "\n\n")
      let severity = r.attr("severity")
      var f: Object = [
        "uuid": uid(), "stig_uuid": id, "group_id": clean(gid), "group_id_src": gid,
        "rule_id": rid, "rule_id_src": source, "rule_title": r.read("title"),
        "rule_version": r.read("version"),
        "weight": r.attr("weight"),
        "severity": severities.contains(severity) ? severity : "unknown",
        "group_tree": tree, "group_title": tree.last?["title"] ?? "", "check_content": check,
        "fix_text": fix,
        "status": "not_reviewed", "comments": "", "finding_details": "", "overrides": Object(),
        "ccis": ids.filter { $0.hasPrefix("CCI-") },
        "legacy_ids": ids.filter { !$0.hasPrefix("CCI-") },
      ]
      if let ref = r.deep("check-content-ref").first {
        f["check_content_ref"] = ["href": ref.attr("href"), "name": ref.attr("name")]
      }
      let desc = r.read("description")
      for (tag, field) in tags {
        if let start = desc.range(of: "<" + tag + ">"),
          let end = desc.range(of: "</" + tag + ">", range: start.upperBound..<desc.endIndex)
        {
          f[field] = String(desc[start.upperBound..<end.lowerBound])
        }
      }
      if f["discussion"] == nil { f["discussion"] = desc }
      if check.isEmpty || fix.isEmpty {
        notes.append(
          rid + " • missing " + (check.isEmpty ? "check " : "") + (fix.isEmpty ? "fix" : ""))
      }
      if !severities.contains(severity) { notes.append(rid + " • unknown severity " + severity) }
      rows.append(Rule(fields: f))
    }
    guard !rows.isEmpty else { throw Issue("No rules in " + name) }
    guides.append(
      Guide(
        fields: [
          "stig_id": key, "stig_name": title, "display_name": title, "uuid": id, "size": rows.count,
          "release_info": release, "version": b.read("version"),
        ], rules: rows))
  }
}
