// Five-mode trajectory matching: Strict, Ordered, Unordered, Subset and Superset.

///|
/// Strategy for comparing an actual tool-call sequence against a reference sequence.
#derive(Eq, @debug.Debug)
pub(all) enum TrajMode {
  Strict
  Ordered
  Unordered
  Subset
  Superset
}

///|
/// Compute a similarity score in `[0.0, 1.0]` comparing `actual` against `expected`
/// under the chosen `TrajMode` using AST-canonicalized JSON equality.
pub fn match_trajectory(
  actual : ArrayView[Json],
  expected : ArrayView[Json],
  mode~ : TrajMode = Unordered,
) -> Double {
  let m = expected.length()
  let n = actual.length()
  if m == 0 && n == 0 {
    return 1.0
  }
  match mode {
    Strict => {
      if m != n {
        return 0.0
      }
      for i = 0; i < m; i = i + 1 {
        if !tool_ast_equal(actual[i], expected[i]) {
          return 0.0
        }
      }
      1.0
    }
    Ordered => {
      if m == 0 || n == 0 {
        return 0.0
      }
      let dp = Array::make((m + 1) * (n + 1), 0)
      for i = 1; i <= m; i = i + 1 {
        for j = 1; j <= n; j = j + 1 {
          if tool_ast_equal(expected[i - 1], actual[j - 1]) {
            dp[i * (n + 1) + j] = dp[(i - 1) * (n + 1) + (j - 1)] + 1
          } else {
            let a = dp[(i - 1) * (n + 1) + j]
            let b = dp[i * (n + 1) + (j - 1)]
            dp[i * (n + 1) + j] = if a > b { a } else { b }
          }
        }
      }
      let lcs = dp[m * (n + 1) + n].to_double()
      let prec = lcs / n.to_double()
      let rec = lcs / m.to_double()
      if prec + rec == 0.0 {
        0.0
      } else {
        2.0 * prec * rec / (prec + rec)
      }
    }
    Unordered => {
      if m == 0 || n == 0 {
        return 0.0
      }
      let mut matched = 0
      let used = Array::make(n, false)
      for r in expected {
        for j = 0; j < n; j = j + 1 {
          if !used[j] && tool_ast_equal(r, actual[j]) {
            used[j] = true
            matched = matched + 1
            break
          }
        }
      }
      let prec = matched.to_double() / n.to_double()
      let rec = matched.to_double() / m.to_double()
      if prec + rec == 0.0 {
        0.0
      } else {
        2.0 * prec * rec / (prec + rec)
      }
    }
    Subset => {
      if n == 0 {
        return 1.0
      }
      let mut covered = 0
      for a in actual {
        let mut found = false
        for r in expected {
          if tool_ast_equal(a, r) {
            found = true
            break
          }
        }
        if found {
          covered = covered + 1
        }
      }
      covered.to_double() / n.to_double()
    }
    Superset => {
      if m == 0 {
        return 1.0
      }
      let mut covered = 0
      for r in expected {
        let mut found = false
        for a in actual {
          if tool_ast_equal(r, a) {
            found = true
            break
          }
        }
        if found {
          covered = covered + 1
        }
      }
      covered.to_double() / m.to_double()
    }
  }
}

///|
/// Tool trajectory F1 scorer comparing `out.trajectory` against `c.reference_steps`.
pub fn trajectory_match_scorer(
  ordered~ : Bool = false,
  threshold~ : Double = 0.5,
  name~ : String = "trajectory_match",
) -> @spec.Scorer {
  let mode = if ordered { Ordered } else { Unordered }
  trajectory_mode_scorer(mode~, threshold~, name~)
}

///|
/// Five-mode trajectory scorer parameterized by `TrajMode`.
pub fn trajectory_mode_scorer(
  mode~ : TrajMode = Unordered,
  threshold~ : Double = 0.5,
  name~ : String = "trajectory_match",
) -> @spec.Scorer {
  (c, out) => {
    match c.reference_steps {
      None =>
        {
          name,
          value: 0.0,
          passed: false,
          reason: Some("missing reference_steps"),
        }
      Some(ref_steps) => {
        let val = match_trajectory(out.trajectory[:], ref_steps[:], mode~)
        let ok = val >= threshold
        {
          name,
          value: val,
          passed: ok,
          reason: if ok {
            None
          } else {
            Some("trajectory score < threshold")
          },
        }
      }
    }
  }
}
