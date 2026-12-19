import Foundation

let reviewKeys = ["status", "finding_details", "comments", "overrides"]
struct Change {
  var guide: String
  var rule: String
  var fields: Object
}
struct ImportOptions {
  var loose = false
  var target = false
  var append = false
}
private func family(_ key: String) -> String {
  key.replacingOccurrences(of: "(?<=\\d)r[0-9]+$", with: "", options: .regularExpression)
}
struct Preview {
  var book: Book
  var lines: [String] = []
  var applied = 0
  static func results(_ data: Data, into book: Book, options: ImportOptions = ImportOptions())
    throws -> Preview
  {
    let root = try xml(data)
    let runs = root.localName == "TestResult" ? [root] : root.deep("TestResult")
    guard runs.count == 1, let run = runs.first else {
      throw Issue("Select XCCDF with one TestResult to avoid mixing assets or runs.")
    }
    let source =
      root.localName == "Benchmark"
      ? root.attr("id") : (run.all("benchmark").first?.attr("id") ?? "")
    let mapping = ["pass": "not_a_finding", "fail": "open", "notapplicable": "not_applicable"]
    var changes: [Change] = []
    var report = [
      "Result target • " + run.all("target").map(\.value).joined(separator: ", "),
      "Destination • " + book.host,
      "Only status and supplied detail, message or remark text transfer. Other scan metadata stays in the original.",
    ]
    for row in run.all("rule-result") {
      let id = clean(row.attr("idref"))
      let result = row.read("result")
      guard let status = mapping[result] else {
        report.append("Skipped \(id) • \(result)")
        continue
      }
      var f: Object = ["status": status]
      let detail = (row.deep("detail") + row.deep("message")).map(\.value).joined(separator: "\n")
      let comment = (row.deep("remark") + row.deep("comment")).map(\.value).joined(separator: "\n")
      if !detail.isEmpty { f["finding_details"] = detail }
      if !comment.isEmpty { f["comments"] = comment }
      changes.append(Change(guide: clean(source), rule: id, fields: f))
    }
    var target: Object = [:]
    if !run.read("target").isEmpty { target["host_name"] = run.read("target") }
    if !run.read("target-address").isEmpty { target["ip_address"] = run.read("target-address") }
    return Preview(book: book, lines: report).matching(changes, options: options, target: target)
  }
  func matching(_ changes: [Change], options: ImportOptions = ImportOptions(), target: Object = [:])
    -> Preview
  {
    var p = self
    var exact = 0
    var loose = 0
    var missed = 0
    var families: [String: [UUID]] = [:]
    var matches: [UUID: [Change]] = [:]
    var index: [String: [UUID]] = [:]
    for g in book.guides {
      for r in g.rules {
        if !r.key.isEmpty {
          families[family(r.key), default: []].append(r.id)
          families[g.key + "|" + family(r.key), default: []].append(r.id)
        }
        for key in Set([r.key, clean(r.fields.str("rule_id_src")), r.fields.str("rule_version")])
        where !key.isEmpty {
          index[key, default: []].append(r.id)
          index[g.key + "|" + key, default: []].append(r.id)
        }
      }
    }
    for c in changes {
      let key = c.guide.isEmpty ? c.rule : c.guide + "|" + c.rule
      var ids = index[key] ?? []
      if ids.isEmpty, family(key) != key, let candidates = families[family(key)],
        candidates.count == 1
      {
        loose += 1
        p.lines.append(
          "Revision mismatch • " + key + (options.loose ? " • included" : " • skipped"))
        guard options.loose else { continue }
        ids = candidates
      } else if ids.count == 1 {
        exact += 1
      }
      guard ids.count == 1, let id = ids.first else {
        missed += 1
        p.lines.append("Unmatched or ambiguous • " + key)
        continue
      }
      matches[id, default: []].append(c)
    }
    for (i, g) in book.guides.enumerated() {
      for (j, r) in g.rules.enumerated() {
        guard let list = matches[r.id] else { continue }
        guard list.count == 1 else {
          p.lines.append("Duplicate input • " + r.key)
          continue
        }
        var diff: [String] = []
        for (k, input) in list[0].fields {
          var v = input
          if options.append, ["comments", "finding_details"].contains(k),
            let incoming = input as? String
          {
            v = [r.fields.str(k), incoming].filter { !$0.isEmpty }.joined(separator: "\n")
          }
          if k == "overrides", let incoming = input as? Object {
            v = r.fields.obj(k).merging(incoming) { _, new in new }
          }
          let before = r.fields[k].map { String(describing: $0) } ?? "—"
          let after = String(describing: v)
          if before != after { diff.append("\(k) • \(before) → \(after)") }
          p.book.guides[i].rules[j].fields[k] = v
        }
        if !diff.isEmpty {
          p.applied += 1
          p.lines.append(r.key + "  " + diff.joined(separator: "\n"))
        }
      }
    }
    p.lines.insert("Exact \(exact) • other revision \(loose) • unresolved \(missed)", at: 0)
    if options.target {
      var t = book.fields.obj("target_data")
      for (k, v) in target where String(describing: v) != String(describing: t[k] ?? "") {
        p.lines.append("Asset • " + k + " • " + t.str(k) + " → " + String(describing: v))
        t[k] = v
        p.applied += 1
      }
      p.book.fields["target_data"] = t
    }
    return p
  }
  static func merge(_ input: Book, into b: Book, options: ImportOptions = ImportOptions())
    -> Preview
  {
    let changes = input.guides.flatMap { g in
      g.rules.map {
        Change(guide: g.key, rule: $0.key, fields: $0.fields.filter { reviewKeys.contains($0.key) })
      }
    }
    return Preview(
      book: b,
      lines: [
        "\(input.host) → \(b.host)",
        "Only supplied review fields and selected target data transfer.",
      ]
    ).matching(changes, options: options, target: input.fields.obj("target_data"))
  }
  static func migrate(_ new: Guide, into b: Book) throws -> Preview {
    let indices = b.guides.indices.filter { b.guides[$0].key == new.key }
    guard indices.count == 1, let i = indices.first else {
      throw Issue("Migration requires one matching benchmark ID.")
    }
    let old = b.guides[i]
    var p = Preview(
      book: b,
      lines: [
        revision(old) + " → " + revision(new),
        "Benchmark metadata is replaced. Save a copy first. Changed rules return to Not Reviewed with previous notes retained.",
      ])
    if p.book.fields.removeValue(forKey: "legacy_xml") != nil {
      p.lines.append("Legacy XML template and unmapped CKL fields will be removed.")
    }
    var next = new
    for (k, v) in old.fields where new.fields[k] == nil { next.fields[k] = v }
    let prior = Dictionary(grouping: old.rules, by: \.group)
    let targets = Dictionary(grouping: new.rules, by: \.group)
    var used = Set<UUID>()
    for (j, r) in new.rules.enumerated() {
      guard !r.group.isEmpty, targets[r.group]?.count == 1, let candidates = prior[r.group],
        candidates.count == 1, let source = candidates.first
      else {
        p.lines.append("New or ambiguous • " + r.group)
        continue
      }
      used.insert(source.id)
      for (k, v) in source.fields where reviewKeys.contains(k) || r.fields[k] == nil {
        next.rules[j].fields[k] = v
      }
      let changed = [
        "rule_id", "rule_title", "check_content", "fix_text", "severity", "discussion",
        "rule_version",
      ].contains { source.fields.str($0) != r.fields.str($0) }
      if changed { next.rules[j].fields["status"] = "not_reviewed" }
      p.lines.append(
        r.group + " • "
          + (changed ? "changed • " + source.status + " → not_reviewed" : "carry " + source.status))
    }
    for r in old.rules where !used.contains(r.id) {
      p.lines.append("Unmatched • will remove \(r.group) \(r.key) • \(r.status) and notes")
    }
    p.book.guides[i] = next
    p.applied = next.rules.count
    return p
  }
}

extension Book {
  func bulk(
    _ ids: Set<UUID>, status: String, note: String, finding: String, override: String,
    reason: String
  ) -> Preview {
    var p = Preview(book: self)
    for (i, g) in self.guides.enumerated() {
      for (j, r) in g.rules.enumerated() where ids.contains(r.id) {
        var f = r.fields
        if !status.isEmpty { f["status"] = status }
        if !override.isEmpty {
          var overrides = f.obj("overrides")
          overrides["severity"] =
            override == "remove" ? nil : ["severity": override, "reason": reason]
          f["overrides"] = overrides
        }
        for (k, v) in ["finding_details": finding, "comments": note] where !v.isEmpty {
          f[k] = [f.str(k), v].filter { !$0.isEmpty }.joined(separator: "\n")
        }
        p.book.guides[i].rules[j].fields = f
        p.lines.append(g.key + " • " + r.key + " • " + r.status + " → " + f.str("status"))
        p.applied += 1
      }
    }
    p.lines.insert(
      "Append finding • \(finding)\nAppend comment • \(note)\nOverride • \(override) \(reason)",
      at: 0)

    return p
  }
}
