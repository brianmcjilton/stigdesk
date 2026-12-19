import Foundation

typealias Object = [String: Any]
extension Dictionary where Key == String, Value == Any {
  func str(_ key: String) -> String {
    self[key] as? String ?? (self[key] as? NSNumber)?.stringValue ?? ""
  }
  func obj(_ key: String) -> Object { self[key] as? Object ?? [:] }
}
struct Issue: LocalizedError {
  var errorDescription: String?
  init(_ message: String) { errorDescription = message }
}
func uid() -> String { UUID().uuidString.lowercased() }
let statuses = ["not_reviewed", "open", "not_a_finding", "not_applicable"]
let severities = ["high", "medium", "low", "unknown"]
func label(_ code: String) -> String { code.replacingOccurrences(of: "_", with: " ").capitalized }
struct Rule: Identifiable {
  let id = UUID()
  var fields: Object
  var group: String { fields.str("group_id") }
  var key: String { fields.str("rule_id") }
  var status: String { fields["status"] as? String ?? statuses[0] }
  var severity: String {
    fields.obj("overrides").obj("severity")["severity"] as? String ?? fields.str("severity")
  }
  func matches(_ search: String, _ level: String, _ state: String) -> Bool {
    (level.isEmpty || severity == level) && (state.isEmpty || status == state)
      && (search.isEmpty
        || fields.values.contains {
          String(describing: $0).localizedCaseInsensitiveContains(search)
        })
  }
}
struct Guide: Identifiable {
  let id = UUID()
  var fields: Object
  var rules: [Rule]
  var key: String { fields.str("stig_id") }
  var name: String { fields.str("stig_name") }
  var object: Object { fields.merging(["rules": rules.map(\.fields)]) { _, v in v } }
}
struct Book {
  var fields: Object = [
    "title": "Untitled", "id": uid(), "cklb_version": "1.0", "active": false, "has_path": true,
    "mode": 1,
    "target_data": [
      "host_name": "", "target_type": "Computing", "role": "None", "is_web_database": false,
      "ip_address": "", "mac_address": "", "fqdn": "", "comments": "", "technology_area": "",
      "web_db_site": "", "web_db_instance": "",
    ] as Object,
  ]
  var guides: [Guide] = []
  var host: String { fields.obj("target_data").str("host_name") }
  var count: Int { guides.reduce(0) { $0 + $1.rules.count } }
  var object: Object { fields.merging(["stigs": guides.map(\.object)]) { _, v in v } }
  init() {}
  init(data: Data, allowEmpty: Bool = false) throws {
    guard var root = try JSONSerialization.jsonObject(with: data) as? Object,
      let list = root.removeValue(forKey: "stigs") as? [Object], allowEmpty || !list.isEmpty,
      root["target_data"] == nil || root["target_data"] is Object
    else { throw Issue("Expected a CKLB checklist with STIGs.") }
    fields = root
    for var item in list {
      guard let rows = item.removeValue(forKey: "rules") as? [Object] else {
        throw Issue("Missing or invalid rules in \(item.str("stig_id"))")
      }
      guides.append(Guide(fields: item, rules: rows.map { Rule(fields: $0) }))
    }
  }
  func data() throws -> Data {
    try JSONSerialization.data(
      withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
  }
}

/// Counts the chosen scope independently of the rule list's temporary filters.
struct StatusSummary {
  private(set) var total = 0
  private(set) var counts: [String: Int] = [:]
  private(set) var unrecognized = 0

  init(_ book: Book, guideID: UUID? = nil) {
    for guide in book.guides where guideID == nil || guide.id == guideID {
      for rule in guide.rules {
        total += 1
        let status = rule.status
        if statuses.contains(status) {
          counts[status, default: 0] += 1
        } else {
          unrecognized += 1
        }
      }
    }
  }

  var reviewed: Int { total - counts["not_reviewed", default: 0] - unrecognized }
}

extension Book {
  // Use the original rule identity even when the list is sorted or filtered.
  mutating func setStatus(_ status: String, ruleID: UUID, guideIndex: Int, ruleIndex: Int) -> Bool {
    guard statuses.contains(status), guides.indices.contains(guideIndex),
      guides[guideIndex].rules.indices.contains(ruleIndex),
      guides[guideIndex].rules[ruleIndex].id == ruleID,
      guides[guideIndex].rules[ruleIndex].status != status
    else { return false }
    guides[guideIndex].rules[ruleIndex].fields["status"] = status
    return true
  }
}
