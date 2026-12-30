// Versioned evaluation baseline snapshots and non-inferiority CI regression gatekeeper.

///|
/// Per-metric non-inferiority threshold stored inside an `EvalBaseline`.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct MetricGate {
  name : String
  baseline_mean : Double
  max_drop : Double
}

///|
/// Cost and latency budget limits enforced alongside metric gates.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct BaselineBudget {
  max_tokens : Int32
  max_latency_us : Double
}

///|
/// Versioned baseline snapshot bound to a dataset fingerprint for CI regression gating.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct EvalBaseline {
  version : String
  dataset_name : String
  fingerprint : String
  alpha : Double
  gates : Array[MetricGate]
  budget : BaselineBudget
}

///|
/// Per-metric gate decision comparing a candidate `Report` against an `EvalBaseline`.
#derive(Eq, @debug.Debug, @json.ToJson)
pub(all) struct GateVerdict {
  metric : String
  baseline_mean : Double
  candidate_mean : Double
  delta : Double
  max_drop : Double
  passed : Bool
}

///|
/// Overall result of verifying a candidate `Report` against an `EvalBaseline`.
#derive(Eq, @debug.Debug, @json.ToJson)
pub(all) struct BaselineResult {
  passed : Bool
  fingerprint_ok : Bool
  budget_ok : Bool
  verdicts : Array[GateVerdict]
  failures : Array[String]
}

///|
/// Capture an `EvalBaseline` snapshot from a reference `Report`.
pub fn EvalBaseline::capture(
  report : @spec.Report,
  version~ : String = "v1",
  max_drop~ : Double = 0.02,
  alpha~ : Double = 0.05,
  max_tokens~ : Int32 = 0,
  max_latency_us~ : Double = 0.0,
) -> EvalBaseline {
  let gates : Array[MetricGate] = []
  for s in report.summaries {
    gates.push({ name: s.name, baseline_mean: s.mean, max_drop, })
  }
  {
    version,
    dataset_name: report.dataset_name,
    fingerprint: report.fingerprint,
    alpha,
    gates,
    budget: { max_tokens, max_latency_us, },
  }
}

///|
/// Verify a candidate `Report` against this `EvalBaseline`.
/// Raises `@spec.Mismatch` when the dataset fingerprint does not match.
pub fn EvalBaseline::verify(
  self : EvalBaseline,
  candidate : @spec.Report,
) -> BaselineResult raise @spec.Refused {
  if candidate.fingerprint != self.fingerprint {
    raise @spec.Mismatch(
      "dataset fingerprint mismatch: expected \{self.fingerprint}, got \{candidate.fingerprint}",
    )
  }
  let verdicts : Array[GateVerdict] = []
  let failures : Array[String] = []
  let mut all_ok = true
  for g in self.gates {
    let cand_mean = match candidate.summary(g.name) {
      Some(s) => s.mean
      None => 0.0
    }
    let delta = cand_mean - g.baseline_mean
    let ok = delta >= -g.max_drop
    if !ok {
      all_ok = false
      failures.push(
        "metric '\{g.name}' regressed by \{delta} (allowed drop <= \{g.max_drop})",
      )
    }
    verdicts.push({
      metric: g.name,
      baseline_mean: g.baseline_mean,
      candidate_mean: cand_mean,
      delta,
      max_drop: g.max_drop,
      passed: ok,
    })
  }
  let mut total_tokens : Int32 = 0
  let mut max_lat = 0.0
  for row in candidate.rows {
    total_tokens = total_tokens + row.tokens
    if row.latency_us > max_lat {
      max_lat = row.latency_us
    }
  }
  let mut budget_ok = true
  if self.budget.max_tokens > 0 && total_tokens > self.budget.max_tokens {
    budget_ok = false
    all_ok = false
    failures.push(
      "token budget exceeded: \{total_tokens} > \{self.budget.max_tokens}",
    )
  }
  if self.budget.max_latency_us > 0.0 && max_lat > self.budget.max_latency_us {
    budget_ok = false
    all_ok = false
    failures.push(
      "latency budget exceeded: \{max_lat} > \{self.budget.max_latency_us}",
    )
  }
  { passed: all_ok, fingerprint_ok: true, budget_ok, verdicts, failures, }
}

///|
/// Serialize an `EvalBaseline` to strict JSON.
pub fn EvalBaseline::to_json_str(self : EvalBaseline) -> String {
  @moonjson.dumps(@json.ToJson::to_json(self))
}

///|
/// Deserialize an `EvalBaseline` from strict JSON.
pub fn EvalBaseline::from_json_str(
  text : String,
) -> EvalBaseline raise @spec.Refused {
  let j = @moonjson.loads(text, flavor=@moonjson.strict) catch {
    _ => raise @spec.Data("invalid baseline JSON")
  }
  @json.from_json(j) catch {
    _ => raise @spec.Data("invalid EvalBaseline schema")
  }
}
