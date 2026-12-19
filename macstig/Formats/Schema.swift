import Foundation

// Interpreter scoped to the vocabulary used in the bundled DISA CKLB 1.0 schema.
// A projection is always a separate copy. Non-null type errors stop export.
struct Schema {
  let root: Object
  init(_ url: URL?) throws {
    guard let url, let s = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? Object,
      s.obj("$defs").count == 3
    else { throw Issue("Missing DISA schema") }
    root = s
  }
  func export(_ book: Book) throws -> (Data, [String]) {
    var losses: [String] = []
    let value = try visit(book.object, root, "$", &losses)
    let data = try JSONSerialization.data(
      withJSONObject: value, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    var remaining: [String] = []
    _ = try visit(JSONSerialization.jsonObject(with: data), root, "$", &remaining)
    guard remaining.isEmpty else { throw Issue("Schema projection failed") }
    return (data, losses)
  }
  private func visit(_ x: Any, _ schema: Object, _ path: String, _ losses: inout [String]) throws
    -> Any
  {
    if let name = schema.str("$ref").split(separator: "/").last {
      return try visit(x, root.obj("$defs").obj(String(name)), path, &losses)
    }
    let types = schema["type"] as? [String] ?? [schema.str("type")]
    var type = "null"
    if x is String { type = "string" }
    if x is Object { type = "object" }
    if x is [Any] { type = "array" }
    if let n = x as? NSNumber {
      type = CFGetTypeID(n) == CFBooleanGetTypeID() ? "boolean" : "number"
      if type == "number", types.contains("integer"), n.doubleValue.rounded() == n.doubleValue {
        type = "integer"
      }
    }
    guard types.contains("") || types.contains(type) else {
      throw Issue("\(path) expected \(types), found \(type)")
    }
    if let s = x as? String {
      if let allowed = schema["enum"] as? [String], !allowed.contains(s) {
        throw Issue("\(path) invalid value \(s)")
      }
      if let fixed = schema["const"] as? String, fixed != s {
        throw Issue("\(path) must equal \(fixed)")
      }
      if schema.str("format") == "uuid", UUID(uuidString: s) == nil {
        throw Issue("\(path) requires a UUID")
      }
    }
    if let a = x as? [Any], let items = schema["items"] as? Object {
      return try a.enumerated().map { try visit($1, items, "\(path)[\($0)]", &losses) }
    }
    guard var o = x as? Object else { return x }
    let required = schema["required"] as? [String] ?? []
    for key in required where o[key] == nil { throw Issue("\(path).\(key) required") }
    for (key, value) in o {
      let p = path + "." + key
      var child = schema.obj("properties")[key] as? Object
      if child == nil, key.range(of: "^[a-zA-Z_]+$", options: .regularExpression) != nil {
        child = schema.obj("patternProperties").values.first as? Object
      }
      if let child {
        if value is NSNull, child["type"] is String, !required.contains(key) {
          losses.append("Omit null • " + p)
          o[key] = nil
        } else {
          o[key] = try visit(value, child, p, &losses)
        }
      } else if schema["additionalProperties"] as? Bool == false {
        losses.append("Omit extension • " + p)
        o[key] = nil
      }
    }
    return o
  }
}
