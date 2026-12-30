///|
/// Scorer comparing the expected JSON value with the output for literal equality; scores 1.0 or 0.0.
pub fn exact_scorer(name~ : String = "exact") -> @spec.Scorer {
  (c, out) => {
    match c.expected {
      None =>
        { name, value: 0.0, passed: false, reason: Some("missing expected"), }
      Some(exp) => {
        let ok = exp == out.output
        {
          name,
          value: if ok {
            1.0
          } else {
            0.0
          },
          passed: ok,
          reason: if ok {
            None
          } else {
            Some("mismatch")
          },
        }
      }
    }
  }
}

///|
/// Scorer comparing expected and output through a `@moontest.Normalizer`; scores 1.0 when equivalent.
pub fn normalized_scorer(
  normalizer : &@moontest.Normalizer,
  name~ : String = "normalized",
) -> @spec.Scorer {
  (c, out) => {
    match c.expected {
      None =>
        { name, value: 0.0, passed: false, reason: Some("missing expected"), }
      Some(exp) => {
        let ok = normalizer.equivalent(exp, out.output)
        {
          name,
          value: if ok {
            1.0
          } else {
            0.0
          },
          passed: ok,
          reason: if ok {
            None
          } else {
            Some("normalized mismatch")
          },
        }
      }
    }
  }
}

///|
/// Scorer comparing one named field when both expected and output are JSON objects.
pub fn json_field_scorer(
  field : String,
  name~ : String = "json_field",
) -> @spec.Scorer {
  (c, out) => {
    let exp_v = match c.expected {
      Some(Object(m)) => m.get(field)
      _ => None
    }
    let got_v = match out.output {
      Object(m) => m.get(field)
      _ => None
    }
    match (exp_v, got_v) {
      (Some(e), Some(g)) => {
        let ok = e == g
        {
          name,
          value: if ok {
            1.0
          } else {
            0.0
          },
          passed: ok,
          reason: if ok {
            None
          } else {
            Some("field '\{field}' mismatch")
          },
        }
      }
      _ =>
        {
          name,
          value: 0.0,
          passed: false,
          reason: Some("missing field '\{field}'"),
        }
    }
  }
}

///|
/// Scorer checking that the output text contains the expected text as a substring.
pub fn contains_scorer(name~ : String = "contains") -> @spec.Scorer {
  (c, out) => {
    match c.expected {
      None =>
        { name, value: 0.0, passed: false, reason: Some("missing expected"), }
      Some(exp) => {
        let needle = @spec.json_text(exp)
        let hay = @spec.json_text(out.output)
        let ok = hay.contains(needle)
        {
          name,
          value: if ok {
            1.0
          } else {
            0.0
          },
          passed: ok,
          reason: if ok {
            None
          } else {
            Some("substring not found")
          },
        }
      }
    }
  }
}

///|
/// Return true when `actual` and `expected` agree within `abs_tol + rel_tol * |expected|`.
pub fn numeric_close(
  actual : Double,
  expected : Double,
  abs_tol~ : Double = 1.0e-6,
  rel_tol~ : Double = 1.0e-6,
) -> Bool {
  let diff = (actual - expected).abs()
  let limit = abs_tol + rel_tol * expected.abs()
  diff <= limit
}

///|
/// Scorer checking numeric JSON values within relative and absolute tolerance.
pub fn numeric_close_scorer(
  abs_tol~ : Double = 1.0e-6,
  rel_tol~ : Double = 1.0e-6,
  name~ : String = "numeric_close",
) -> @spec.Scorer {
  (c, out) => {
    match (c.expected, out.output) {
      (Some(Number(e, ..)), Number(a, ..)) => {
        let ok = numeric_close(a, e, abs_tol~, rel_tol~)
        {
          name,
          value: if ok {
            1.0
          } else {
            0.0
          },
          passed: ok,
          reason: if ok {
            None
          } else {
            Some("numeric mismatch: got \{a}, expected \{e}")
          },
        }
      }
      _ =>
        {
          name,
          value: 0.0,
          passed: false,
          reason: Some("expected numeric values"),
        }
    }
  }
}

///|
/// Evaluate a base scorer against multiple candidate references and keep the best score.
pub fn any_reference(
  base : @spec.Scorer,
  references : Array[Json],
  name~ : String = "any_reference",
) -> @spec.Scorer {
  (c, out) => {
    if references.length() == 0 {
      return {
        name,
        value: 0.0,
        passed: false,
        reason: Some("no references provided"),
      }
    }
    let mut best = base({ ..c, expected: Some(references[0]), }, out)
    for i = 1; i < references.length(); i = i + 1 {
      let s = base({ ..c, expected: Some(references[i]), }, out)
      if s.value > best.value || (s.value == best.value && s.passed) {
        best = s
      }
    }
    { ..best, name, }
  }
}
