// Environment state-diff evaluation checking outcome equivalence independent of path taken.

///|
/// Structural diff between an actual final environment state map and an expected state map.
#derive(Eq, @debug.Debug)
pub(all) struct StateDiff {
  matched : Array[String]
  missing : Array[String]
  mismatched : Array[String]
  score : Double
}

///|
/// Compare two final environment state maps key-by-key using AST-canonical JSON equality.
pub fn diff_state(
  actual : Map[String, Json],
  expected : Map[String, Json],
) -> StateDiff {
  let matched : Array[String] = []
  let missing : Array[String] = []
  let mismatched : Array[String] = []
  for kv in expected {
    match actual.get(kv.0) {
      None => missing.push(kv.0)
      Some(av) =>
        if tool_ast_equal(av, kv.1) {
          matched.push(kv.0)
        } else {
          mismatched.push(kv.0)
        }
    }
  }
  let total = expected.length()
  let score = if total == 0 {
    1.0
  } else {
    matched.length().to_double() / total.to_double()
  }
  { matched, missing, mismatched, score, }
}

///|
/// Open `@spec.Metric` evaluating the final environment snapshot inside `out.output`
/// against `c.expected`, ignoring the intermediate tool path taken.
pub struct StateDiffMetric {
  label : String
  threshold : Double
}

///|
/// Construct a `StateDiffMetric` passing when the fraction of matched state keys reaches `threshold`.
pub fn StateDiffMetric::new(
  threshold~ : Double = 1.0,
  name~ : String = "state_diff",
) -> StateDiffMetric {
  { label: name, threshold, }
}

///|
pub impl @spec.Metric for StateDiffMetric with fn name(self) {
  self.label
}

///|
pub impl @spec.Metric for StateDiffMetric with fn score(self, c, out) {
  match (c.expected, out.output) {
    (Some(Object(exp)), Object(act)) => {
      let d = diff_state(act, exp)
      let ok = d.score >= self.threshold
      let reason : String? = if ok {
        None
      } else {
        Some(
          "missing=[" +
          d.missing.join(",") +
          "] mismatched=[" +
          d.mismatched.join(",") +
          "]",
        )
      }
      @spec.EvalScore::new(self.label, d.score, ok, reason?)
    }
    _ =>
      @spec.EvalScore::new(
        self.label,
        0.0,
        false,
        reason="expected JSON object state snapshots",
      )
  }
}
