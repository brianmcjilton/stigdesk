import XCTest

@testable import STIGFormats

final class FormatsTests: XCTestCase {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
  func fixture(_ prefix: String) throws -> Data {
    let folder = root.appendingPathComponent("Tests/Data")
    return try Data(
      contentsOf: XCTUnwrap(
        FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).first {
          $0.lastPathComponent.hasPrefix(prefix)
        }))
  }
  func sample() throws -> Book {
    var library = Library()
    try library.add(fixture("Library"), "Manual.ZIP")
    var b = Book()
    b.guides = library.guides
    b.fields["title"] = "Synthetic training checklist"
    b.fields["target_data"] =
      [
        "host_name": "training.example.invalid", "target_type": "Computing", "role": "None",
        "is_web_database": false,
      ] as Object
    return b
  }
  func testLibrary() throws {
    var b = try sample()
    XCTAssertEqual(b.guides.count, 2)
    XCTAssertEqual(b.count, 20)
    let rule = b.guides[0].rules[0]
    XCTAssertTrue(rule.matches(rule.group, "", "not_reviewed"))
    XCTAssertFalse(rule.fields.str("check_content").isEmpty)
    XCTAssertFalse(rule.fields.str("fix_text").isEmpty)
    b.guides[0].rules[0].fields["status"] = "open"
    b.guides[0].rules[0].fields["comments"] = "café ✨"
    b.guides[0].rules[0].fields["finding_details"] = "a\nb"
    let schema = try Schema(root.appendingPathComponent("macstig/schema.json"))
    let (data, loss) = try schema.export(b)
    XCTAssertEqual(loss.count, 2)
    let copy = try Book(data: data)
    XCTAssertEqual(copy.guides[0].rules[0].fields.str("comments"), "café ✨")
    XCTAssertEqual(copy.guides[0].rules[0].status, "open")
    XCTAssertEqual(copy.guides[0].rules[0].fields.str("finding_details"), "a\nb")
    XCTAssertTrue(try schema.export(copy).1.isEmpty)
    if let out = ProcessInfo.processInfo.environment["CKLB_OUT"] {
      try data.write(to: URL(fileURLWithPath: out))
    }
    b.guides[0].rules[0].fields["status"] = "pass"
    XCTAssertThrowsError(try schema.export(b))
  }
  func testPublicFiles() throws {
    let synthetic = Data("""
      {"title":"Training","id":"dbbab743-bd45-47ab-9b73-72b3df8a2100",
       "target_data":{"host_name":"example.invalid"},"extension":{"version":2},
       "stigs":[{"stig_id":"TRAINING","rules":[{"status":"open","extra":{"notes":["one","two"]}}]}]}
      """.utf8)
    for input in [try fixture("Asset_a-multi"), synthetic] {
      let b = try Book(data: input)
      XCTAssertEqual(
        try JSONSerialization.jsonObject(with: input) as? NSDictionary,
        try JSONSerialization.jsonObject(with: b.data()) as? NSDictionary)
    }
  }
  func testBadInputs() {
    var l = Library()
    XCTAssertThrowsError(try l.add(Data("broken".utf8), "bad.zip"))
    XCTAssertThrowsError(try xml(Data("<!DOCTYPE x><x/>".utf8)))
    XCTAssertThrowsError(try Book(data: Data("{}".utf8)))
  }
}
extension FormatsTests {
  func testLegacy() throws {
    var b = try Book.open(fixture("Asset_a-VPN_TRUNCATED-V2R5.ckl"), legacy: true)
    XCTAssertEqual(b.count, 10)
    b.guides[0].rules[0].fields["comments"] = "a < b & c"
    let data = try b.legacy().0
    XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("<TARGET_KEY>2777</TARGET_KEY>"))
    let reopened = try Book.open(data, legacy: true)
    XCTAssertEqual(reopened.guides[0].rules[0].fields.str("comments"), "a < b & c")
    XCTAssertEqual(try Book.open(sample().legacy().0, legacy: true).count, 20)
  }
}
extension FormatsTests {
  func testResults() throws {
    let b = try sample()
    let p = try Preview.results(fixture("Asset_a-VPN_TRUNCATED-V2R5-xccdf"), into: b)
    let vpn = try XCTUnwrap(p.book.guides.first { $0.key == "VPN_TRUNCATED" })
    XCTAssertEqual(vpn.rules[0].status, "not_a_finding")
    XCTAssertEqual(vpn.rules[0].fields.str("finding_details"), "xyz")
    XCTAssertEqual(vpn.rules[1].status, "open")
    XCTAssertEqual(vpn.rules[2].status, "not_applicable")
    XCTAssertTrue(p.lines.contains { $0.contains("notchecked") })
    XCTAssertTrue(b.guides.flatMap(\.rules).allSatisfy { $0.status == "not_reviewed" })
    for ns in ["1.1", "1.2"] {
      let result =
        "<TestResult xmlns='http://checklists.nist.gov/xccdf/\(ns)'><rule-result idref='SV-207184r695317_rule'><result>fail</result></rule-result><rule-result idref='missing'><result>pass</result></rule-result></TestResult>"
      let q = try Preview.results(Data(result.utf8), into: b)
      XCTAssertEqual(q.applied, 1)
      XCTAssertTrue(q.lines.contains { $0.contains("missing") })
    }
  }
  func testMergeAndMigration() throws {
    var b = try sample()
    var revised = b.guides[0]
    b.guides[0].rules[0].fields["status"] = "open"
    b.guides[0].rules[0].fields["comments"] = "retain"
    let p = Preview.merge(b, into: try sample())
    XCTAssertEqual(p.applied, 1)
    revised.rules[0].fields["check_content"] = "New"
    revised.rules.removeLast()
    let q = try Preview.migrate(revised, into: b)
    XCTAssertEqual(q.book.guides[0].rules[0].status, "not_reviewed")
    XCTAssertEqual(q.book.guides[0].rules[0].fields.str("comments"), "retain")
    XCTAssertTrue(q.lines.contains { $0.contains("Unmatched") })
  }
}
extension FormatsTests {
  func testReports() throws {
    var b = try sample()
    let note = "test,\"one\"\n<script>"
    b.guides[0].rules[0].fields["comments"] = note
    let csv = b.csv()
    let p = try Preview.csv(csv, into: sample())
    XCTAssertEqual(p.book.guides[0].rules[0].fields.str("comments"), note)
    XCTAssertFalse(String(decoding: b.html(), as: UTF8.self).contains("<script>"))
    XCTAssertThrowsError(try Preview.csv(Data("wrong".utf8), into: b))
    XCTAssertThrowsError(
      try Preview.csv(
        Data(
          String(decoding: csv, as: UTF8.self).replacingOccurrences(
            of: "Not Reviewed", with: "FAIL"
          ).utf8), into: b))
  }
}
extension FormatsTests {
  func testApplicability() throws {
    let catalog = try Catalog(root.appendingPathComponent("macstig"))
    let cloud = Asset(name: "Cloud", kind: "cloud_service", label: "cloud_service")
    let vm = Asset(
      parent: cloud.id, name: "VM", kind: "vm",
      label: catalog.category("vm")?.options.first?.id ?? "")
    let os = Asset(parent: vm.id, name: "OS", kind: "os", label: "win11")
    var tree = CollectionFile(assets: [cloud, vm, os])
    try tree.validate(catalog)
    XCTAssertTrue(
      tree.documents(catalog, flat: false).contains {
        $0.contains("Cloud / VM / OS • Microsoft_Windows_11_STIG")
      })
    let copy = try JSONDecoder().decode(CollectionFile.self, from: JSONEncoder().encode(tree))
    let merged = tree.merged(copy)
    XCTAssertEqual(merged.ordered().count, 6)
    try merged.validate(catalog)
    tree.assets[0].parent = vm.id
    XCTAssertThrowsError(try tree.validate(catalog))
  }
}
extension FormatsTests {
  func testLooseAndTarget() throws {
    let b = try sample()
    var incoming = b
    incoming.fields["target_data"] = ["host_name": "Synthetic"]
    incoming.guides[0].rules[0].fields["rule_id"] = "SV-999999r123"
    incoming.guides[0].rules[0].fields["comments"] = "from source"
    var to = b
    to.guides[0].rules[0].fields["rule_id"] = "SV-999999r987"
    to.guides[0].rules[0].fields["comments"] = "mine"
    XCTAssertEqual(Preview.merge(incoming, into: to).applied, 0)
    let p = Preview.merge(
      incoming, into: to, options: ImportOptions(loose: true, target: true, append: true))
    XCTAssertEqual(p.book.host, "Synthetic")
    XCTAssertEqual(p.book.guides[0].rules[0].fields.str("comments"), "mine\nfrom source")
  }
  func testSchemaAndExtensions() throws {
    let schema = try Schema(root.appendingPathComponent("macstig/schema.json"))
    var b = try Book(data: fixture("Asset_a-multi"))
    b.guides[0].rules[0].fields["extra"] = ["revision": 77]
    b.guides[0].rules[0].fields["comments"] = "edited"
    let copy = try Book(data: b.data())
    XCTAssertEqual(copy.guides[0].rules[0].fields.obj("extra").str("revision"), "77")
    let (bytes, losses) = try schema.export(copy)
    XCTAssertTrue(losses.contains { $0.contains("extra") })
    XCTAssertTrue(try schema.export(Book(data: bytes)).1.isEmpty)
    if let out = ProcessInfo.processInfo.environment["CKLB_OUT"] {
      try bytes.write(to: URL(fileURLWithPath: out + ".public.cklb"))
    }
    b.fields["id"] = "bad"
    XCTAssertThrowsError(try schema.export(b))
  }
}
extension FormatsTests {
  func testBulkIsolation() throws {
    let b = try sample()
    let p = b.bulk(
      [b.guides[0].rules[0].id], status: "open", note: "mine", finding: "detail", override: "high",
      reason: "synthetic")
    XCTAssertEqual(p.applied, 1)
    XCTAssertEqual(p.book.guides[0].rules[0].fields.str("comments"), "mine")
    XCTAssertEqual(p.book.guides[0].rules[0].severity, "high")
    XCTAssertEqual(p.book.guides[0].rules[1].status, "not_reviewed")
    XCTAssertEqual(b.guides[0].rules[0].status, "not_reviewed")
    _ = try Schema(root.appendingPathComponent("macstig/schema.json")).export(p.book)
  }
  func testViewerExportsWhenSupplied() throws {
    let folder = root.appendingPathComponent("Tests/Data/Viewer")
    let files = try FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: nil
    ).filter { $0.pathExtension.lowercased() == "cklb" }
    guard !files.isEmpty else {
      throw XCTSkip("No confirmed public or synthetic Viewer-produced CKLB provided")
    }
    let schema = try Schema(root.appendingPathComponent("macstig/schema.json"))
    for url in files {
      let bytes = try Data(contentsOf: url)
      let b = try Book(data: bytes)
      XCTAssertEqual(
        try JSONSerialization.jsonObject(with: bytes) as? NSDictionary,
        try JSONSerialization.jsonObject(with: b.data()) as? NSDictionary)
      let (out, loss) = try schema.export(b)
      print(url.lastPathComponent, loss)
      XCTAssertEqual(try Book(data: out).count, b.count)
    }
  }
}

extension FormatsTests {
  func testStatusSummary() throws {
    var b = try sample()
    XCTAssertEqual(StatusSummary(b).counts, ["not_reviewed": 20])
    for (index, status) in statuses.enumerated() {
      b.guides[0].rules[index].fields["status"] = status
    }
    b.guides[1].rules[0].fields["status"] = "open"
    let summary = StatusSummary(b)
    XCTAssertEqual(summary.total, 20)
    XCTAssertEqual(summary.reviewed, 4)
    XCTAssertEqual(
      summary.counts,
      [
        "not_a_finding": 1, "not_applicable": 1, "open": 2, "not_reviewed": 16,
      ])
    let selected = StatusSummary(b, guideID: b.guides[0].id)
    XCTAssertEqual(selected.total, 10)
    XCTAssertEqual(selected.counts["open"], 1)
    let reopened = try Book(data: b.data())
    XCTAssertEqual(StatusSummary(reopened).counts, summary.counts)
    let edited = b.bulk(
      Set(b.guides[0].rules.map(\.id)), status: "not_applicable",
      note: "", finding: "", override: "", reason: ""
    ).book
    XCTAssertEqual(StatusSummary(edited).counts["not_applicable"], 10)
  }

  func testEmptyAndUnknownStatuses() {
    XCTAssertEqual(StatusSummary(Book()).total, 0)
    var b = Book()
    b.guides = [Guide(fields: [:], rules: [Rule(fields: [:]), Rule(fields: ["status": "other"])])]
    let summary = StatusSummary(b)
    XCTAssertEqual(summary.reviewed, 0)
    XCTAssertEqual(summary.unrecognized, 1)
    XCTAssertEqual(summary.counts["not_reviewed"], 1)
  }
}

extension FormatsTests {
  func testSingleRuleStatusAction() throws {
    var book = try sample()
    book.guides[1].rules[3].fields["comments"] = "preserve"
    let rule = book.guides[1].rules[3]
    XCTAssertFalse(book.setStatus("open", ruleID: rule.id, guideIndex: 0, ruleIndex: 3))
    XCTAssertFalse(book.setStatus("invalid", ruleID: rule.id, guideIndex: 1, ruleIndex: 3))
    for status in ["not_a_finding", "not_applicable", "open", "not_reviewed"] {
      XCTAssertTrue(book.setStatus(status, ruleID: rule.id, guideIndex: 1, ruleIndex: 3))
      XCTAssertFalse(book.setStatus(status, ruleID: rule.id, guideIndex: 1, ruleIndex: 3))
      let copy = try Book(data: book.data())
      XCTAssertEqual(copy.guides[1].rules[3].status, status)
      XCTAssertEqual(copy.guides[1].rules[3].fields.str("comments"), "preserve")
      XCTAssertEqual(StatusSummary(copy).counts[status], status == "not_reviewed" ? 20 : 1)
      XCTAssertEqual(copy.guides[0].rules[3].status, "not_reviewed")
    }
  }
}

extension FormatsTests {
  func testMultilineReviewNotes() throws {
    var book = try sample()
    let details = "First line\n  indented line\n\nLast line\n"
    let comments = "Résumé\n\nSecond paragraph\n\titem"
    book.guides[0].rules[0].fields["finding_details"] = details
    book.guides[0].rules[0].fields["comments"] = comments
    let strict = try Schema(root.appendingPathComponent("macstig/schema.json")).export(book).0
    for data in [try book.data(), strict] {
      let rule = try Book(data: data).guides[0].rules[0]
      XCTAssertEqual(rule.fields.str("finding_details"), details)
      XCTAssertEqual(rule.fields.str("comments"), comments)
    }
  }
}
