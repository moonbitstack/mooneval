///|
/// Configuration record for evaluation runners, merged through `@moonknob`.
#derive(Eq, @debug.Debug)
pub(all) struct EvalConfig {
  concurrency : Int32
  token_budget : Int32
  timeout_us : Double
  alpha : Double
  fail_fast : Bool
}

///|
/// Default preset evaluation configuration.
pub fn EvalConfig::preset() -> EvalConfig {
  {
    concurrency: 1,
    token_budget: 0,
    timeout_us: 0.0,
    alpha: 0.05,
    fail_fast: false,
  }
}

///|
/// Merge `Preset < config < flat` overrides using `@moonknob.Merge`.
pub fn EvalConfig::resolve(
  config? : EvalConfig,
  concurrency? : Int32,
  token_budget? : Int32,
  timeout_us? : Double,
  alpha? : Double,
  fail_fast? : Bool,
  wins~ : @moonknob.Wins = @moonknob.Extra,
) -> EvalConfig {
  let m = @moonknob.Merge::new(wins)
  let base = config.unwrap_or(EvalConfig::preset())
  {
    concurrency: m.pick("concurrency", base.concurrency, concurrency),
    token_budget: m.pick("token_budget", base.token_budget, token_budget),
    timeout_us: m.pick("timeout_us", base.timeout_us, timeout_us),
    alpha: m.pick("alpha", base.alpha, alpha),
    fail_fast: m.pick("fail_fast", base.fail_fast, fail_fast),
  }
}

///|
fn check_budget(
  cfg : EvalConfig,
  total_tokens : Int32,
  latency_us : Double,
) -> Unit raise Refused {
  if cfg.token_budget > 0 && total_tokens > cfg.token_budget {
    raise Budget("token budget exceeded: \{total_tokens} > \{cfg.token_budget}")
  }
  if cfg.timeout_us > 0.0 && latency_us > cfg.timeout_us {
    raise Budget("latency budget exceeded: \{latency_us} > \{cfg.timeout_us}")
  }
}

///|
fn lookup_cassette(
  cassette : @moontest_diff.Cassette?,
  key : String,
) -> EvalOutput? {
  match cassette {
    Some(cas) =>
      match cas.lookup(key) {
        Some(j) => Some(@json.from_json(j)) catch { _ => None }
        None => None
      }
    None => None
  }
}

///|
fn record_cassette(
  cassette : @moontest_diff.Cassette?,
  key : String,
  out : EvalOutput,
) -> Unit {
  match cassette {
    Some(cas) => cas.record(key, @json.ToJson::to_json(out))
    None => ()
  }
}

///|
/// Synchronous evaluation runner with optional normalizer, `@moonknob` budget config and `Cassette` replay.
pub fn evaluate_sync(
  target : (Json) -> EvalOutput raise,
  cases : ArrayView[Case],
  scorers : ArrayView[Scorer],
  dataset_name~ : String = "eval",
  normalizer? : &@moontest.Normalizer,
  cassette? : @moontest_diff.Cassette,
  config? : EvalConfig,
) -> Report raise {
  let cfg = config.unwrap_or(EvalConfig::preset())
  let rows : Array[EvalRow] = []
  let mut total_tokens : Int32 = 0
  for c in cases {
    let key = "case:\{dataset_name}:\{c.id}:\{@moonjson.dumps(c.input)}"
    let raw_out = match lookup_cassette(cassette, key) {
      Some(cached) => cached
      None => {
        let produced = target(c.input)
        record_cassette(cassette, key, produced)
        produced
      }
    }
    total_tokens = total_tokens + raw_out.tokens
    check_budget(cfg, total_tokens, raw_out.latency_us)
    let out = match normalizer {
      Some(norm) => { ..raw_out, output: norm.normalize_json(raw_out.output), }
      None => raw_out
    }
    let scores : Array[@moontest.Score] = []
    for sc in scorers {
      let s = sc(c, out)
      scores.push(s)
      if cfg.fail_fast && !s.passed {
        break
      }
    }
    rows.push({
      case_id: c.id,
      scores,
      tokens: out.tokens,
      latency_us: out.latency_us,
    })
  }
  let ds = Dataset::new(dataset_name, cases.to_owned())
  {
    dataset_name,
    fingerprint: ds.fingerprint,
    rows,
    summaries: summarize_rows(rows),
  }
}

///|
/// Synchronous evaluation runner over open `Metric` trait objects.
pub fn evaluate_metrics(
  target : (Json) -> EvalOutput raise,
  cases : ArrayView[Case],
  metrics : ArrayView[&Metric],
  dataset_name~ : String = "eval",
  normalizer? : &@moontest.Normalizer,
  cassette? : @moontest_diff.Cassette,
  config? : EvalConfig,
) -> Report raise {
  let scorers : Array[Scorer] = []
  for m in metrics {
    let mm = m
    scorers.push((c, out) => mm.score(c, out).score)
  }
  evaluate_sync(
    target,
    cases,
    scorers[:],
    dataset_name~,
    normalizer?,
    cassette?,
    config?,
  )
}

///|
/// Asynchronous evaluation runner supporting LLM-as-Judge, async targets and `Cassette` replay.
pub async fn evaluate(
  target : async (Json) -> EvalOutput,
  cases : ArrayView[Case],
  scorers : ArrayView[AsyncScorer],
  dataset_name~ : String = "eval",
  normalizer? : &@moontest.Normalizer,
  cassette? : @moontest_diff.Cassette,
  config? : EvalConfig,
) -> Report {
  let cfg = config.unwrap_or(EvalConfig::preset())
  let rows : Array[EvalRow] = []
  let mut total_tokens : Int32 = 0
  for c in cases {
    let key = "case:\{dataset_name}:\{c.id}:\{@moonjson.dumps(c.input)}"
    let raw_out = match lookup_cassette(cassette, key) {
      Some(cached) => cached
      None => {
        let produced = target(c.input)
        record_cassette(cassette, key, produced)
        produced
      }
    }
    total_tokens = total_tokens + raw_out.tokens
    check_budget(cfg, total_tokens, raw_out.latency_us)
    let out = match normalizer {
      Some(norm) => { ..raw_out, output: norm.normalize_json(raw_out.output), }
      None => raw_out
    }
    let scores : Array[@moontest.Score] = []
    for sc in scorers {
      let s = sc(c, out)
      scores.push(s)
      if cfg.fail_fast && !s.passed {
        break
      }
    }
    rows.push({
      case_id: c.id,
      scores,
      tokens: out.tokens,
      latency_us: out.latency_us,
    })
  }
  let ds = Dataset::new(dataset_name, cases.to_owned())
  {
    dataset_name,
    fingerprint: ds.fingerprint,
    rows,
    summaries: summarize_rows(rows),
  }
}
