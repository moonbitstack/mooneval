// JSON Pointer local equivalence and required-key contract checks.

///|
/// Navigate a JSON document using RFC 6901 JSON Pointer syntax (e.g. `/a/0/b`).
pub fn json_pointer(doc : Json, pointer : String) -> Json? {
  if pointer == "" || pointer == "/" {
    return Some(doc)
  }
  if !pointer.has_prefix("/") {
    return None
  }
  let mut cur = doc
  let parts = pointer.split("/")
  let mut idx = 0
  for part_v in parts {
    if idx == 0 {
      idx = 1
      continue
    }
    let raw = part_v.to_owned()
    let key = raw.replace(old="~1", new="/").replace(old="~0", new="~")
    match cur {
      Object(m) =>
        match m.get(key) {
          Some(next) => cur = next
          None => return None
        }
      Array(xs) => {
        let mut parsed = 0
        if key.length() == 0 {
          return None
        }
        for ch in key {
          if ch < '0' || ch > '9' {
            return None
          }
          parsed = parsed * 10 + (ch.to_int() - '0'.to_int())
        }
        if parsed < 0 || parsed >= xs.length() {
          return None
        }
        cur = xs[parsed]
      }
      _ => return None
    }
  }
  Some(cur)
}

///|
/// Return the first missing JSON Pointer path among `required`, or `None` when
/// all required paths exist.
pub fn missing_pointer(doc : Json, required : ArrayView[String]) -> String? {
  for p in required {
    if json_pointer(doc, p) is None {
      return Some(p)
    }
  }
  None
}

///|
/// Compare two JSON documents at a specific JSON Pointer path.
pub fn pointer_equal(actual : Json, expected : Json, pointer : String) -> Bool {
  match (json_pointer(actual, pointer), json_pointer(expected, pointer)) {
    (Some(a), Some(b)) => a == b
    _ => false
  }
}

///|
/// Validate `instance` against a JSON Schema document via `moonschema`,
/// returning the list of failing instance JSON Pointer paths (empty if valid).
pub fn schema_faults(
  schema_doc : Json,
  instance : Json,
) -> Array[String] raise @moonschema.Refused {
  let schema = @moonschema.Schema::new(schema_doc)
  schema.faults(instance).map(fn(f) { f.at })
}

///|
/// Evaluate whether `text` matches regular expression `pattern` via `moonregex`.
pub fn regex_matches(
  pattern : StringView,
  text : String,
) -> Bool raise @regex_parse.Refused {
  @moonregex.search(pattern, text) is Some(_)
}
