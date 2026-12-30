///|
/// Synchronous scorer: receives a case and produced output and returns a `@moontest.Score` or raises.
pub type Scorer = (Case, EvalOutput) -> @moontest.Score raise

///|
/// Asynchronous scorer used by `evaluate`, such as the model judge.
pub type AsyncScorer = async (Case, EvalOutput) -> @moontest.Score

///|
/// Clamp a floating-point score into the closed unit interval `[0.0, 1.0]`.
pub fn clamp_unit(x : Double) -> Double {
  if x < 0.0 {
    0.0
  } else if x > 1.0 {
    1.0
  } else {
    x
  }
}

///|
/// Rich evaluation result combining a bounded `@moontest.Score`, optional sub-scores and natural-language rationale.
#derive(Eq, @debug.Debug)
pub(all) struct EvalScore {
  score : @moontest.Score
  subscores : Array[@moontest.Score]
  rationale : String?
}

///|
/// Build an `EvalScore` with bounded value in `[0.0, 1.0]`.
pub fn EvalScore::new(
  name : String,
  value : Double,
  passed : Bool,
  reason? : String,
  rationale? : String,
  subscores~ : Array[@moontest.Score] = [],
) -> EvalScore {
  {
    score: { name, value: clamp_unit(value), passed, reason, },
    subscores,
    rationale,
  }
}

///|
/// Open synchronous metric contract allowing custom domain scorers to compose directly in runners and optimizers.
pub(open) trait Metric {
  fn name(Self) -> String
  fn score(Self, Case, EvalOutput) -> EvalScore raise
}

///|
/// Open asynchronous metric contract for model judges, remote sandboxes and multi-model ensembles.
pub(open) trait AsyncMetric {
  fn name(Self) -> String
  fn score(Self, Case, EvalOutput) -> EvalScore
}

///|
/// Lift a synchronous `Scorer` closure into a `Metric` implementation.
pub struct FnMetric {
  label : String
  f : Scorer
}

///|
/// Construct a `FnMetric` wrapping a `Scorer` closure.
pub fn FnMetric::of(label : String, f : Scorer) -> FnMetric {
  { label, f, }
}

///|
pub impl Metric for FnMetric with fn name(self) {
  self.label
}

///|
pub impl Metric for FnMetric with fn score(self, c, out) {
  let s = (self.f)(c, out)
  {
    score: { ..s, value: clamp_unit(s.value), },
    subscores: [s],
    rationale: s.reason,
  }
}

///|
/// Weighted convex combination of synchronous `Metric` implementations.
pub struct WeightedMetric {
  label : String
  parts : Array[(Double, &Metric)]
  threshold : Double
}

///|
/// Combine `(weight, metric)` pairs into a bounded `[0.0, 1.0]` composite metric.
pub fn weighted_all(
  parts : Array[(Double, &Metric)],
  threshold~ : Double = 0.5,
  name~ : String = "weighted",
) -> WeightedMetric {
  { label: name, parts, threshold, }
}

///|
pub impl Metric for WeightedMetric with fn name(self) {
  self.label
}

///|
pub impl Metric for WeightedMetric with fn score(self, c, out) {
  let mut w_sum = 0.0
  let mut v_sum = 0.0
  let subs : Array[@moontest.Score] = []
  let reasons : Array[String] = []
  for part in self.parts {
    let w = if part.0 < 0.0 { 0.0 } else { part.0 }
    if w == 0.0 {
      continue
    }
    let es = part.1.score(c, out)
    let v = clamp_unit(es.score.value)
    w_sum = w_sum + w
    v_sum = v_sum + w * v
    subs.push({ ..es.score, value: v, })
    match es.score.reason {
      Some(r) => reasons.push("\{es.score.name}: \{r}")
      None => ()
    }
  }
  let val = if w_sum <= 0.0 { 0.0 } else { clamp_unit(v_sum / w_sum) }
  let ok = val >= self.threshold
  let reason : String? = if reasons.length() == 0 {
    None
  } else {
    Some(reasons.join("; "))
  }
  {
    score: { name: self.label, value: val, passed: ok, reason, },
    subscores: subs,
    rationale: reason,
  }
}

///|
/// Hard-gate combinator: score is the minimum across all component metrics and passes only when every component passes.
pub struct GateMetric {
  label : String
  parts : Array[&Metric]
}

///|
/// Combine metrics with a strict minimum gate (one failure fails the composite score).
pub fn min_gate(parts : Array[&Metric], name~ : String = "gate") -> GateMetric {
  { label: name, parts, }
}

///|
pub impl Metric for GateMetric with fn name(self) {
  self.label
}

///|
pub impl Metric for GateMetric with fn score(self, c, out) {
  if self.parts.length() == 0 {
    return EvalScore::new(self.label, 1.0, true)
  }
  let mut min_v = 1.0
  let mut all_ok = true
  let subs : Array[@moontest.Score] = []
  let reasons : Array[String] = []
  for part in self.parts {
    let es = part.score(c, out)
    let v = clamp_unit(es.score.value)
    if v < min_v {
      min_v = v
    }
    if !es.score.passed {
      all_ok = false
    }
    subs.push({ ..es.score, value: v, })
    match es.score.reason {
      Some(r) => reasons.push("\{es.score.name}: \{r}")
      None => ()
    }
  }
  let reason : String? = if reasons.length() == 0 {
    None
  } else {
    Some(reasons.join("; "))
  }
  {
    score: { name: self.label, value: min_v, passed: all_ok, reason, },
    subscores: subs,
    rationale: reason,
  }
}
