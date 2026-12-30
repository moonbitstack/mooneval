// Key-order-independent canonical AST equality for tool-call arguments.

///|
/// Serialize JSON with deterministically sorted object keys for structural equivalence checks.
pub fn canonical_json(j : Json) -> String {
  match j {
    Object(m) => {
      let keys : Array[String] = []
      for kv in m {
        keys.push(kv.0)
      }
      keys.sort()
      let parts : Array[String] = []
      for k in keys {
        let v = canonical_json(m[k])
        parts.push("\{@moonjson.dumps(Json::string(k))}:\{v}")
      }
      "{" + parts.join(",") + "}"
    }
    Array(xs) => {
      let parts : Array[String] = []
      for x in xs {
        parts.push(canonical_json(x))
      }
      "[" + parts.join(",") + "]"
    }
    Number(n, ..) =>
      if n == 0.0 {
        "0"
      } else {
        let s = n.to_string()
        if s.has_suffix(".0") {
          s[0:s.length() - 2].to_owned()
        } else {
          s
        }
      }
    other => @moonjson.dumps(other)
  }
}

///|
/// Compare two tool-call JSON payloads independent of object key order and numeric `.0` formatting.
pub fn tool_ast_equal(actual : Json, expected : Json) -> Bool {
  canonical_json(actual) == canonical_json(expected)
}

///|
/// Check whether every required argument key in `expected_args` matches `actual_args` structurally.
pub fn tool_args_match(
  actual_args : Map[String, Json],
  expected_args : Map[String, Json],
) -> Bool {
  for kv in expected_args {
    match actual_args.get(kv.0) {
      Some(av) => if !tool_ast_equal(av, kv.1) { return false }
      None => return false
    }
  }
  true
}
