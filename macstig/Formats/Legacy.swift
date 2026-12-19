import Foundation

private let assets = [
  "ROLE": "role", "ASSET_TYPE": "target_type", "HOST_NAME": "host_name", "HOST_IP": "ip_address",
  "HOST_MAC": "mac_address", "HOST_FQDN": "fqdn", "TECH_AREA": "technology_area",
  "WEB_OR_DATABASE": "is_web_database", "WEB_DB_SITE": "web_db_site",
  "WEB_DB_INSTANCE": "web_db_instance",
]
private let columns = [
  "Vuln_Num": "group_id", "Severity": "severity", "Weight": "weight", "Group_Title": "group_title",
  "Rule_ID": "rule_id_src", "Rule_Ver": "rule_version", "Rule_Title": "rule_title",
  "Vuln_Discuss": "discussion", "IA_Controls": "ia_controls", "Check_Content": "check_content",
  "Fix_Text": "fix_text", "False_Positives": "false_positives",
  "False_Negatives": "false_negatives", "Documentable": "documentable",
  "Mitigations": "mitigations", "Potential_Impact": "potential_impacts",
  "Third_Party_Tools": "third_party_tools", "Mitigation_Control": "mitigation_control",
  "Responsibility": "responsibility", "Security_Override_Guidance": "security_override_guidance",
  "STIGRef": "stig_ref", "TargetKey": "target_key",
]
private let names = ["Not_Reviewed", "Open", "NotAFinding", "Not_Applicable"]
private let infoKeys = [
  "version", "classification", "customname", "stigid", "description", "filename", "releaseinfo",
  "title", "uuid", "notice", "source",
]
extension XMLElement {
  @discardableResult func put(_ tag: String, _ value: String? = nil) -> XMLElement {
    let n = XMLElement(name: tag)
    addChild(n)
    n.stringValue = value
    return n
  }
  func replace(_ tag: String, _ value: String) {
    let n = all(tag).first ?? put(tag)
    if n.stringValue != value { n.stringValue = value }
  }
}
extension Book {
  static func open(_ bytes: Data, legacy: Bool) throws -> Book {
    if !legacy { return try Book(data: bytes) }
    let root = try xml(bytes)
    guard root.localName == "CHECKLIST", let a = root.all("ASSET").first else {
      throw Issue("Expected CKL with ASSET")
    }
    var b = Book()
    var target = Object()
    b.fields["legacy_xml"] = String(decoding: bytes, as: UTF8.self)
    for (k, v) in assets { target[v] = a.read(k) }
    target["is_web_database"] = a.read("WEB_OR_DATABASE").lowercased() == "true"
    b.fields["target_data"] = target
    b.fields["title"] = b.host
    for s in root.deep("iSTIG") {
      var info = [String: String]()
      for n in s.deep("SI_DATA") { info[n.read("SID_NAME")] = n.read("SID_DATA") }
      let id = uid()
      var rules: [Rule] = []
      for v in s.all("VULN") {
        var f: Object = [
          "uuid": uid(), "stig_uuid": id, "comments": v.read("COMMENTS"),
          "finding_details": v.read("FINDING_DETAILS"),
        ]
        var ccis: [String] = []
        var legacy: [String] = []
        for n in v.all("STIG_DATA") {
          let k = n.read("VULN_ATTRIBUTE")
          let value = n.read("ATTRIBUTE_DATA")
          if let key = columns[k] { f[key] = value }
          if k == "CCI_REF" { ccis.append(value) }
          if k == "LEGACY_ID" { legacy.append(value) }
        }
        f["ccis"] = ccis
        f["legacy_ids"] = legacy
        f["rule_id"] = clean(f.str("rule_id_src"))
        guard let index = names.firstIndex(of: v.read("STATUS")) else {
          throw Issue("Unsupported CKL status • " + v.read("STATUS"))
        }
        f["status"] = statuses[index]
        if !v.read("SEVERITY_OVERRIDE").isEmpty {
          f["overrides"] = [
            "severity": [
              "severity": v.read("SEVERITY_OVERRIDE"), "reason": v.read("SEVERITY_JUSTIFICATION"),
            ]
          ]
        }
        rules.append(Rule(fields: f))
      }
      let key = info["stigid"] ?? ""
      let title = info["title"] ?? key
      b.guides.append(
        Guide(
          fields: [
            "stig_id": key, "stig_name": title, "display_name": title,
            "version": info["version"] ?? "", "release_info": info["releaseinfo"] ?? "", "uuid": id,
            "size": rules.count,
          ], rules: rules))
    }
    guard b.count > 0 else { throw Issue("Empty CKL") }
    return b
  }
  func legacy() throws -> (Data, [String]) {
    let source = fields.str("legacy_xml")
    let root = source.isEmpty ? XMLElement(name: "CHECKLIST") : try xml(Data(source.utf8))
    let a = root.all("ASSET").first ?? root.put("ASSET")
    let t = fields.obj("target_data")
    for k in [
      "ROLE", "ASSET_TYPE", "MARKING", "HOST_NAME", "HOST_IP", "HOST_MAC", "HOST_GUID", "HOST_FQDN",
      "TECH_AREA", "TARGET_KEY", "WEB_OR_DATABASE", "WEB_DB_SITE", "WEB_DB_INSTANCE",
    ] {
      if let key = assets[k] {
        a.replace(
          k, key == "is_web_database" ? ((t[key] as? Bool) == true ? "true" : "false") : t.str(key))
      } else if source.isEmpty {
        a.put(k, k == "MARKING" ? "NONE" : "")
      }
    }
    let container = root.all("STIGS").first ?? root.put("STIGS")
    let list = container.all("iSTIG")
    if !source.isEmpty && list.count != guides.count {
      throw Issue("Legacy template no longer matches the checklist")
    }
    var warnings = [
      "CKL carries legacy asset, rule and review fields only. Checklist JSON metadata, extensions, group trees, check references and asset comments are not mapped. Keep your CKLB."
    ]
    for (i, g) in guides.enumerated() {
      let s = source.isEmpty ? container.put("iSTIG") : list[i]
      if source.isEmpty {
        let info = s.put("STIG_INFO")
        let map = [
          "stigid": g.key, "title": g.name, "releaseinfo": g.fields.str("release_info"),
          "version": g.fields.str("version"), "uuid": g.fields.str("uuid"),
        ]
        if g.fields.str("version").isEmpty { warnings.append(g.key + " • no STIG version") }
        for k in infoKeys {
          let n = info.put("SI_DATA")
          n.put("SID_NAME", k)
          n.put("SID_DATA", map[k] ?? "")
        }
      }
      let rows = s.all("VULN")
      if !source.isEmpty && rows.count != g.rules.count { throw Issue("Legacy rule count changed") }
      for (j, r) in g.rules.enumerated() {
        let v = source.isEmpty ? s.put("VULN") : rows[j]
        if source.isEmpty {
          func add(_ key: String, _ value: String) {
            let n = v.put("STIG_DATA")
            n.put("VULN_ATTRIBUTE", key)
            n.put("ATTRIBUTE_DATA", value)
          }
          for (k, key) in columns.sorted(by: { $0.key < $1.key }) {
            add(
              k,
              key == "rule_id_src" && r.fields.str(key).isEmpty
                ? r.key + "_rule" : r.fields.str(key))
          }
          for c in r.fields["ccis"] as? [String] ?? [] { add("CCI_REF", c) }
          for c in r.fields["legacy_ids"] as? [String] ?? [] { add("LEGACY_ID", c) }
        } else {
          let original =
            v.all("STIG_DATA").first { $0.read("VULN_ATTRIBUTE") == "Rule_ID" }?.read(
              "ATTRIBUTE_DATA") ?? ""
          guard clean(original) == r.key else { throw Issue("Legacy rule changed • " + r.key) }
        }
        guard let index = statuses.firstIndex(of: r.status) else {
          throw Issue("Unknown status • " + r.status)
        }
        v.replace("STATUS", names[index])
        v.replace("FINDING_DETAILS", r.fields.str("finding_details"))
        v.replace("COMMENTS", r.fields.str("comments"))
        let override = r.fields.obj("overrides").obj("severity")
        v.replace("SEVERITY_OVERRIDE", override.str("severity"))
        v.replace("SEVERITY_JUSTIFICATION", override.str("reason"))
      }
    }
    let data = Data(("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" + root.xmlString).utf8)
    _ = try xml(data)
    return (data, warnings)
  }
}
