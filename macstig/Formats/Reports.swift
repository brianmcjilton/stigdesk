import Foundation

func escapeHTML(_ text: String) -> String {
  text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
    .replacingOccurrences(of: ">", with: "&gt;")
}
func page(_ title: String, _ body: String) -> Data {
  Data(
    """
    <!doctype html><html lang="en"><meta charset="utf-8"><title>\(escapeHTML(title))</title>
    <style>body{max-width:840px;margin:4em auto;font:15px/1.5 -apple-system,sans-serif;color:#172838}
    h2{border-bottom:2px solid #286679;padding-top:1em}h3,h2,h4{break-after:avoid}h4{margin-bottom:0;color:#245770}
    p{white-space:pre-wrap;overflow-wrap:anywhere;margin-top:4px}article{border-top:1px solid #aac;padding:1em 0}
    @media print{body{margin:0;font-size:10pt}h2{break-before:page}h2:first-of-type{break-before:auto}}</style>
    <body><h1>\(escapeHTML(title))</h1>\(body)</body></html>
    """.utf8)
}
let csvHeader = [
  "Benchmark ID", "Rule ID", "Status", "Comments", "Finding Details", "Severity Override",
  "Severity Override Reason", "FQDN", "IP Address", "MAC Address", "Host Name", "Technology Area",
]
let targetKeys = ["fqdn", "ip_address", "mac_address", "host_name", "technology_area"]
let areas = [
  "None", "Application Review", "Boundary Security", "CDS Admin Review", "CDS Technical Review",
  "Database Review", "Domain Name System (DNS)", "Exchange Server",
  "Host Based System Security (HBSS)", "Internal Network", "Mobility", "Releasable Networks (REL)",
  "Traditional Security", "Unix OS", "VVOIP Review", "Web Review", "Windows OS", "Other Review",
  "Workstation", "Member Server", "Domain Controller",
]

extension Book {
  func html() -> Data {
    var body = "<p>" + escapeHTML(host) + " • \(count) rules</p>"
    for g in guides where !g.rules.isEmpty {
      body += "<h2>" + escapeHTML(g.name) + "</h2><p>" + escapeHTML(revision(g)) + "</p>"
      for r in g.rules {
        body +=
          "<article><b>"
          + escapeHTML(
            [r.group, r.key, label(r.severity), label(r.status)].joined(separator: " • "))
          + "</b><h3>" + escapeHTML(r.fields.str("rule_title")) + "</h3>"
        for k in ["finding_details", "comments", "check_content", "fix_text", "discussion"] {
          body += "<h4>" + label(k) + "</h4><p>" + escapeHTML(r.fields.str(k)) + "</p>"
        }
        body += "</article>"
      }
    }
    return page(fields.str("title"), body)
  }
  func csv() -> Data {
    func line(_ cells: [String]) -> String {
      cells.map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }.joined(
        separator: ",") + "\r\n"
    }
    var text = line(
      csvHeader + ["Group ID", "Severity", "Rule Title", "Check Content", "Fix Text"])
    let asset = targetKeys.map { fields.obj("target_data").str($0) }
    for g in guides {
      for r in g.rules {
        let o = r.fields.obj("overrides").obj("severity")
        var row = [
          g.key, r.key, label(r.status), r.fields.str("comments"), r.fields.str("finding_details"),
          o.str("severity"), o.str("reason"),
        ]
        row += asset
        row += [
          r.group, r.fields.str("severity"), r.fields.str("rule_title"),
          r.fields.str("check_content"), r.fields.str("fix_text"),
        ]
        text += line(row)
      }
    }
    return Data(text.utf8)
  }
}
func csvRows(_ data: Data) throws -> [[String]] {
  guard let text = String(data: data, encoding: .utf8) else { throw Issue("Expected UTF-8 CSV") }
  var rows: [[String]] = []
  var row: [String] = []
  var cell = ""
  var quoted = false
  var closed = false
  for c in text.drop(while: { $0 == "\u{feff}" }) {
    if quoted {
      if c == "\"" {
        quoted = false
        closed = true
      } else {
        cell.append(c)
      }
    } else if c == "\"" && (cell.isEmpty || closed) {
      if closed { cell.append(c) }
      quoted = true
      closed = false
    } else if c == "," || c.isNewline {
      row.append(cell)
      cell = ""
      closed = false
      if c.isNewline {
        if row != [""] { rows.append(row) }
        row = []
      }
    } else if closed || c == "\"" {
      throw Issue("Malformed CSV quotes")
    } else {
      cell.append(c)
    }
  }
  guard !quoted else { throw Issue("Unclosed CSV quote") }
  if !row.isEmpty || !cell.isEmpty { rows.append(row + [cell]) }
  return rows
}
extension Preview {
  static func csv(_ bytes: Data, into b: Book) throws -> Preview {
    let rows = try csvRows(bytes)
    guard let header = rows.first, Set(header).count == header.count,
      csvHeader.allSatisfy(header.contains)
    else { throw Issue("Expected unique headers including " + csvHeader.joined(separator: ", ")) }
    var changes: [Change] = []
    var target = [String: String]()
    for (i, row) in rows.dropFirst().enumerated() {
      let bad = Issue(
        "Invalid CSV record \(i+2). Check column count, IDs, status, override, reason and asset consistency."
      )
      guard row.count == header.count else { throw bad }
      let map = Dictionary(uniqueKeysWithValues: zip(header, row))
      func get(_ n: Int) -> String { map[csvHeader[n]] ?? "" }
      let state = get(2).lowercased().replacingOccurrences(of: " ", with: "_")
      guard !get(0).isEmpty, !get(1).isEmpty, state.isEmpty || statuses.contains(state) else {
        throw bad
      }
      var f: Object = [
        "status": state.isEmpty ? "not_reviewed" : state, "comments": get(3),
        "finding_details": get(4),
      ]
      if !get(5).isEmpty {
        guard severities.prefix(3).contains(get(5).lowercased()),
          !get(6).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { throw bad }
        f["overrides"] = ["severity": ["severity": get(5).lowercased(), "reason": get(6)]]
      }
      for (offset, key) in targetKeys.enumerated() {
        let v = get(offset + 7)
        if v.isEmpty { continue }
        if let old = target[key], old != v { throw bad }
        if key == "technology_area", !areas.contains(where: { $0.lowercased() == v.lowercased() }) {
          throw bad
        }
        target[key] = v
      }
      changes.append(Change(guide: clean(get(0)), rule: clean(get(1)), fields: f))
    }
    var p = Preview(
      book: b, lines: ["Reference columns are ignored. Blank overrides retain current values."]
    ).matching(changes)
    var t = b.fields.obj("target_data")
    for (key, value) in target where t.str(key) != value {
      p.lines.append(key + " • " + t.str(key) + " → " + value)
      t[key] = value
    }
    if p.lines.contains(where: { $0.hasPrefix("Unmatched") }) && p.applied == 0 { return p }
    if target.contains(where: { b.fields.obj("target_data").str($0.key) != $0.value }) {
      p.applied += 1
      p.book.fields["target_data"] = t
    }
    return p
  }
}
