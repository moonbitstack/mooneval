// Trajectory graph-transition compliance and first-divergence root-cause locator.

///|
/// Verify every consecutive step pair `(actual[i], actual[i + 1])` is allowed
/// by `allowed_edges`. Returns the first offending step index, or `None`.
pub fn check_transitions(
  actual : ArrayView[String],
  allowed_edges : ArrayView[(String, String)],
) -> Int32? {
  if actual.length() <= 1 {
    return None
  }
  for i = 0; i < actual.length() - 1; i = i + 1 {
    let from_node = actual[i]
    let to_node = actual[i + 1]
    let mut ok = false
    for e in allowed_edges {
      if e.0 == from_node && e.1 == to_node {
        ok = true
        break
      }
    }
    if !ok {
      return Some(i + 1)
    }
  }
  None
}

///|
/// Locate the first step index where `actual` diverges from `expected`.
/// Returns `None` when both trajectories match identically.
pub fn failed_step(
  actual : ArrayView[String],
  expected : ArrayView[String],
) -> Int32? {
  let m = if actual.length() < expected.length() {
    actual.length()
  } else {
    expected.length()
  }
  for i = 0; i < m; i = i + 1 {
    if actual[i] != expected[i] {
      return Some(i)
    }
  }
  if actual.length() != expected.length() {
    return Some(m)
  }
  None
}

///|
/// Penalize redundant tool-call loops relative to an optimal step count.
/// Returns `1.0` when `actual_steps <= optimal_steps`, otherwise
/// `optimal_steps / actual_steps`.
pub fn step_efficiency(actual_steps : Int32, optimal_steps : Int32) -> Double {
  if optimal_steps <= 0 {
    return if actual_steps == 0 { 1.0 } else { 0.0 }
  }
  if actual_steps <= optimal_steps {
    1.0
  } else {
    optimal_steps.to_double() / actual_steps.to_double()
  }
}
