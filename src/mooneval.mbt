///|
/// Re-exports `@moontest.Score` and `@moontest.Normalizer` so callers can use them through this package.
pub using @moontest {type Score, trait Normalizer}

///|
/// Error raised by dataset loading, evaluation summaries and report comparison.
#derive(Eq, @debug.Debug)
pub(all) suberror Refused {
  Data(String)
  Empty(String)
  Shape(String)
  ProviderErr(String)
}

///|
pub impl Show for Refused with fn output(self, logger) {
  match self {
    Data(m) => logger.write_string("Data(\{m})")
    Empty(m) => logger.write_string("Empty(\{m})")
    Shape(m) => logger.write_string("Shape(\{m})")
    ProviderErr(m) => logger.write_string("ProviderErr(\{m})")
  }
}

///|
/// One evaluation case: input, optional expected value, optional reference tool steps, retrieved context and free-form metadata.
#derive(Eq, @debug.Debug, ToJson, FromJson)
pub(all) struct Case {
  id : String
  input : Json
  expected : Json?
  reference_steps : Array[Json]?
  context : Array[String]
  meta : Map[String, Json]
}

///|
/// Builds a case with defaults: no expected value, no reference steps, empty context and empty metadata.
pub fn Case::new(
  id : String,
  input : Json,
  expected? : Json,
  reference_steps? : Array[Json],
  context~ : Array[String] = [],
  meta~ : Map[String, Json] = Map([]),
) -> Case {
  { id, input, expected, reference_steps, context, meta, }
}

///|
/// What a target produced for one case: output value, tool trajectory, retrieved context, token usage and latency.
#derive(Eq, @debug.Debug, ToJson, FromJson)
pub(all) struct EvalOutput {
  output : Json
  trajectory : Array[Json]
  context : Array[String]
  tokens : Int32
  latency_us : Double
}

///|
/// Builds an output with an empty trajectory and context and zero tokens and latency.
pub fn EvalOutput::new(
  output : Json,
  trajectory~ : Array[Json] = [],
  context~ : Array[String] = [],
  tokens~ : Int32 = 0,
  latency_us~ : Double = 0.0,
) -> EvalOutput {
  { output, trajectory, context, tokens, latency_us, }
}

///|
/// A named collection of cases with an FNV-1a 64 fingerprint over its serialized cases.
#derive(Eq, @debug.Debug)
pub(all) struct Dataset {
  name : String
  cases : Array[Case]
  fingerprint : String
}

///|
fn compute_fingerprint(cases : Array[Case]) -> String {
  let mut h : UInt64 = 14695981039346656037UL
  for c in cases {
    let s = @moonjson.dumps(@json.ToJson::to_json(c))
    for i = 0; i < s.length(); i = i + 1 {
      h = h ^ s[i].to_uint64()
      h = h * 1099511628211UL
    }
  }
  "fnv1a64-\{h}"
}

///|
/// Builds a dataset and computes its fingerprint.
pub fn Dataset::new(name : String, cases : Array[Case]) -> Dataset {
  { name, cases, fingerprint: compute_fingerprint(cases), }
}

///|
/// Parses one `Case` JSON object per non-empty line using strict JSON.
pub fn Dataset::from_jsonl(
  name : String,
  text : String,
) -> Dataset raise Refused {
  let cases : Array[Case] = []
  for line_view in text.split("\n") {
    let line = line_view.to_owned().trim().to_owned()
    if line.length() == 0 {
      continue
    }
    let j = @moonjson.loads(line, @moonjson.strict) catch {
      _ => raise Data("invalid JSONL line: \{line}")
    }
    let c : Case = @json.from_json(j) catch {
      _ => raise Data("invalid Case schema in JSONL")
    }
    cases.push(c)
  }
  Dataset::new(name, cases)
}

///|
/// Loads a CSV dataset with a header row. Requires an `input` column and uses optional `id` and `expected` columns; missing ids become `row-N`.
pub fn Dataset::from_csv(name : String, text : String) -> Dataset raise Refused {
  let (hdr_opt, rows) = @mooncsv.parse_string(text) catch {
    _ => raise Data("invalid CSV dataset")
  }
  let headers = match hdr_opt {
    Some(h) => h.fields()
    None => raise Empty("CSV dataset missing header row")
  }
  let mut id_idx = -1
  let mut in_idx = -1
  let mut exp_idx = -1
  for i = 0; i < headers.length(); i = i + 1 {
    if headers[i] == "id" {
      id_idx = i
    } else if headers[i] == "input" {
      in_idx = i
    } else if headers[i] == "expected" {
      exp_idx = i
    }
  }
  if in_idx < 0 {
    raise Shape("CSV dataset requires an 'input' column")
  }
  let cases : Array[Case] = []
  for r_i = 0; r_i < rows.length(); r_i = r_i + 1 {
    let f = rows[r_i].fields()
    let cid = if id_idx >= 0 && id_idx < f.length() {
      f[id_idx]
    } else {
      "row-\{r_i}"
    }
    let inp = Json::string(if in_idx < f.length() { f[in_idx] } else { "" })
    let exp : Json? = if exp_idx >= 0 &&
      exp_idx < f.length() &&
      f[exp_idx].length() > 0 {
      Some(Json::string(f[exp_idx]))
    } else {
      None
    }
    cases.push(Case::new(cid, inp, expected?=exp))
  }
  Dataset::new(name, cases)
}

///|
/// Serializes cases to CSV with `id`, `input` and `expected` columns.
pub fn Dataset::to_csv(self : Dataset) -> String raise Refused {
  let rows : Array[Array[String]] = []
  for c in self.cases {
    let inp = match c.input {
      String(s) => s
      other => @moonjson.dumps(other)
    }
    let exp = match c.expected {
      Some(String(s)) => s
      Some(other) => @moonjson.dumps(other)
      None => ""
    }
    rows.push([c.id, inp, exp])
  }
  @mooncsv.dumps(rows[:], headers=["id", "input", "expected"][:]) catch {
    _ => raise Data("CSV serialization failed")
  }
}

///|
/// Synchronous scorer: receives a case and produced output and returns a `@moontest.Score` or raises.
pub type Scorer = (Case, EvalOutput) -> @moontest.Score raise

///|
/// Asynchronous scorer used by `evaluate`, such as the model judge.
pub type AsyncScorer = async (Case, EvalOutput) -> @moontest.Score

///|
/// Per-case result row: case id, every score, token count and latency.
#derive(Eq, @debug.Debug, @json.ToJson)
pub(all) struct EvalRow {
  case_id : String
  scores : Array[@moontest.Score]
  tokens : Int32
  latency_us : Double
}

///|
/// Aggregate statistics for one metric across cases: count, passed count, pass rate, mean and sample standard deviation.
#derive(Eq, @debug.Debug, @json.ToJson)
pub(all) struct MetricSummary {
  name : String
  count : Int32
  passed : Int32
  pass_rate : Double
  mean : Double
  std : Double
}

///|
/// Result of an evaluation run: dataset name and fingerprint, rows and per-metric summaries.
#derive(Eq, @debug.Debug, @json.ToJson)
pub(all) struct Report {
  dataset_name : String
  fingerprint : String
  rows : Array[EvalRow]
  summaries : Array[MetricSummary]
}

///|
/// Paired comparison for one metric against a baseline: means, difference, t statistic, p value, confidence interval and flags.
#derive(Eq, @debug.Debug, @json.ToJson)
pub(all) struct RegressionItem {
  metric : String
  baseline_mean : Double
  candidate_mean : Double
  mean_delta : Double
  t_stat : Double
  p_value : Double
  ci_lower : Double
  ci_upper : Double
  significant : Bool
  improved : Bool
}

///|
/// Result of `Report::compare`: the chosen alpha level and one item per metric.
#derive(Eq, @debug.Debug, @json.ToJson)
pub(all) struct RegressionSummary {
  alpha : Double
  items : Array[RegressionItem]
}

///|
fn json_to_text(j : Json) -> String {
  match j {
    String(s) => s
    other => @moonjson.dumps(other)
  }
}

///|
fn tokenize_words(s : String) -> Array[String] {
  let words : Array[String] = []
  let mut cur = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i]
    let is_alnum = (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9')
    if is_alnum {
      let low = if ch >= 'A' && ch <= 'Z' {
        (ch.to_int() + 32).unsafe_to_char()
      } else {
        ch.to_int().unsafe_to_char()
      }
      cur.write_char(low)
    } else {
      let w = cur.to_string()
      if w.length() > 0 {
        words.push(w)
        cur = StringBuilder()
      }
    }
  }
  let tail = cur.to_string()
  if tail.length() > 0 {
    words.push(tail)
  }
  words
}

///|
/// Scorer comparing the expected JSON value with the output for literal equality; scores 1.0 or 0.0.
pub fn exact_scorer(name~ : String = "exact") -> Scorer {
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
) -> Scorer {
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
) -> Scorer {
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
pub fn contains_scorer(name~ : String = "contains") -> Scorer {
  (c, out) => {
    match c.expected {
      None =>
        { name, value: 0.0, passed: false, reason: Some("missing expected"), }
      Some(exp) => {
        let needle = json_to_text(exp)
        let hay = json_to_text(out.output)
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
/// Scorer computing bag-of-words cosine similarity between expected and output text; passes at or above `threshold`.
pub fn cosine_sim_scorer(
  threshold~ : Double = 0.5,
  name~ : String = "cosine_sim",
) -> Scorer {
  (c, out) => {
    match c.expected {
      None =>
        { name, value: 0.0, passed: false, reason: Some("missing expected"), }
      Some(exp) => {
        let wa = tokenize_words(json_to_text(exp))
        let wb = tokenize_words(json_to_text(out.output))
        let ca : Map[String, Double] = Map([])
        let cb : Map[String, Double] = Map([])
        for w in wa {
          ca[w] = ca.get(w).unwrap_or(0.0) + 1.0
        }
        for w in wb {
          cb[w] = cb.get(w).unwrap_or(0.0) + 1.0
        }
        let mut dot = 0.0
        let mut na = 0.0
        let mut nb = 0.0
        for k, va in ca {
          na = na + va * va
          dot = dot + va * cb.get(k).unwrap_or(0.0)
        }
        for _, vb in cb {
          nb = nb + vb * vb
        }
        let sim = if na == 0.0 || nb == 0.0 {
          0.0
        } else {
          dot / (na.sqrt() * nb.sqrt())
        }
        {
          name,
          value: sim,
          passed: sim >= threshold,
          reason: if sim >= threshold {
            None
          } else {
            Some("below threshold")
          },
        }
      }
    }
  }
}

///|
/// Tool trajectory F1 scorer comparing `out.trajectory` against `c.reference_steps`.
pub fn trajectory_match_scorer(
  ordered~ : Bool = false,
  threshold~ : Double = 0.5,
  name~ : String = "trajectory_match",
) -> Scorer {
  (c, out) => {
    match c.reference_steps {
      None =>
        {
          name,
          value: 0.0,
          passed: false,
          reason: Some("missing reference_steps"),
        }
      Some(ref_steps) =>
        if ref_steps.length() == 0 && out.trajectory.length() == 0 {
          { name, value: 1.0, passed: true, reason: None, }
        } else if ref_steps.length() == 0 || out.trajectory.length() == 0 {
          { name, value: 0.0, passed: false, reason: Some("empty trajectory"), }
        } else if ordered {
          // Longest common subsequence F1
          let m = ref_steps.length()
          let n = out.trajectory.length()
          let dp = Array::make((m + 1) * (n + 1), 0)
          for i = 1; i <= m; i = i + 1 {
            for j = 1; j <= n; j = j + 1 {
              if ref_steps[i - 1] == out.trajectory[j - 1] {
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
          let f1 = if prec + rec == 0.0 {
            0.0
          } else {
            2.0 * prec * rec / (prec + rec)
          }
          {
            name,
            value: f1,
            passed: f1 >= threshold,
            reason: if f1 >= threshold {
              None
            } else {
              Some("ordered F1 < threshold")
            },
          }
        } else {
          let mut matched = 0
          let used = Array::make(out.trajectory.length(), false)
          for r in ref_steps {
            for j = 0; j < out.trajectory.length(); j = j + 1 {
              if !used[j] && r == out.trajectory[j] {
                used[j] = true
                matched = matched + 1
                break
              }
            }
          }
          let prec = matched.to_double() / out.trajectory.length().to_double()
          let rec = matched.to_double() / ref_steps.length().to_double()
          let f1 = if prec + rec == 0.0 {
            0.0
          } else {
            2.0 * prec * rec / (prec + rec)
          }
          {
            name,
            value: f1,
            passed: f1 >= threshold,
            reason: if f1 >= threshold {
              None
            } else {
              Some("unordered F1 < threshold")
            },
          }
        }
    }
  }
}

///|
/// Fraction of answer content tokens grounded in the retrieved context.
pub fn rag_faithfulness_scorer(
  threshold~ : Double = 0.5,
  name~ : String = "rag_faithfulness",
) -> Scorer {
  (c, out) => {
    let ctx_src = if out.context.length() > 0 { out.context } else { c.context }
    if ctx_src.length() == 0 {
      return { name, value: 0.0, passed: false, reason: Some("no context"), }
    }
    let ctx_set : Map[String, Bool] = Map([])
    for doc in ctx_src {
      for w in tokenize_words(doc) {
        ctx_set[w] = true
      }
    }
    let ans_words = tokenize_words(json_to_text(out.output))
    if ans_words.length() == 0 {
      return { name, value: 0.0, passed: false, reason: Some("empty answer"), }
    }
    let mut grounded = 0
    for w in ans_words {
      if ctx_set.contains(w) {
        grounded = grounded + 1
      }
    }
    let score = grounded.to_double() / ans_words.length().to_double()
    {
      name,
      value: score,
      passed: score >= threshold,
      reason: if score >= threshold {
        None
      } else {
        Some("ungrounded tokens")
      },
    }
  }
}

///|
/// Fraction of query keywords covered by retrieved context.
pub fn rag_relevance_scorer(
  threshold~ : Double = 0.5,
  name~ : String = "rag_relevance",
) -> Scorer {
  (c, out) => {
    let ctx_src = if out.context.length() > 0 { out.context } else { c.context }
    if ctx_src.length() == 0 {
      return { name, value: 0.0, passed: false, reason: Some("no context"), }
    }
    let ctx_set : Map[String, Bool] = Map([])
    for doc in ctx_src {
      for w in tokenize_words(doc) {
        ctx_set[w] = true
      }
    }
    let q_words = tokenize_words(json_to_text(c.input))
    if q_words.length() == 0 {
      return { name, value: 1.0, passed: true, reason: None, }
    }
    let mut hit = 0
    for w in q_words {
      if ctx_set.contains(w) {
        hit = hit + 1
      }
    }
    let score = hit.to_double() / q_words.length().to_double()
    {
      name,
      value: score,
      passed: score >= threshold,
      reason: if score >= threshold {
        None
      } else {
        Some("low relevance")
      },
    }
  }
}

///|
/// LLM-as-Judge scorer backed by `@moonmuse.Provider` with optional deterministic `@moontest/diff.Cassette` replay.
pub fn llm_judge_scorer(
  provider : &@moonmuse.Provider,
  model~ : String = "gpt-4o-mini",
  rubric~ : String = "Score 0.0 to 1.0 for correctness.",
  threshold~ : Double = 0.7,
  cassette? : @moontest_diff.Cassette,
  name~ : String = "llm_judge",
) -> AsyncScorer {
  async fn(c, out) {
    let key = "\{name}:\{c.id}:\{@moonjson.dumps(out.output)}"
    let cached = match cassette {
      Some(cas) => cas.lookup(key)
      None => None
    }
    let reply_text = match cached {
      Some(String(s)) => s
      Some(other) => @moonjson.dumps(other)
      None => {
        let prompt = "Rubric: \{rubric}\nInput: \{@moonjson.dumps(c.input)}\nOutput: \{@moonjson.dumps(out.output)}\nReply with JSON {\"score\": <0..1>, \"reason\": \"...\"}."
        let req = @moonmuse.Request::new(
          model,
          [@moonmuse.Message::user(prompt)],
          temperature=0.0,
        )
        let rep = provider.chat(req) catch {
          _ => raise ProviderErr("llm_judge provider call failed")
        }
        let txt = rep.text()
        match cassette {
          Some(cas) => cas.record(key, Json::string(txt))
          None => ()
        }
        txt
      }
    }
    let parsed = @moonjson.loads(reply_text, @moonjson.strict) catch {
      _ => Json::object(Map([("score", Json::number(0.0))]))
    }
    let val = match parsed {
      Object(m) =>
        match m.get("score") {
          Some(Number(n, ..)) => n
          _ => 0.0
        }
      Number(n, ..) => n
      _ => 0.0
    }
    {
      name,
      value: val,
      passed: val >= threshold,
      reason: if val >= threshold {
        None
      } else {
        Some("judge score < threshold")
      },
    }
  }
}

///|
fn summarize_rows(rows : Array[EvalRow]) -> Array[MetricSummary] raise Refused {
  if rows.length() == 0 {
    return []
  }
  let order : Array[String] = []
  let vals_by : Map[String, Array[Double]] = Map([])
  let pass_by : Map[String, Int32] = Map([])
  for row in rows {
    for sc in row.scores {
      if !vals_by.contains(sc.name) {
        order.push(sc.name)
        vals_by[sc.name] = []
        pass_by[sc.name] = 0
      }
      vals_by[sc.name].push(sc.value)
      if sc.passed {
        pass_by[sc.name] = pass_by[sc.name] + 1
      }
    }
  }
  let out : Array[MetricSummary] = []
  for mname in order {
    let xs = vals_by[mname]
    let m = @moonstat.mean(xs[:]) catch {
      _ => raise Data("moonstat::mean failed")
    }
    let sd = if xs.length() > 1 {
      @moonstat.std(xs[:], ddof=1) catch {
        _ => 0.0
      }
    } else {
      0.0
    }
    let p = pass_by[mname]
    out.push({
      name: mname,
      count: xs.length(),
      passed: p,
      pass_rate: p.to_double() / xs.length().to_double(),
      mean: m,
      std: sd,
    })
  }
  out
}

///|
/// Synchronous evaluation runner.
pub fn evaluate_sync(
  target : (Json) -> EvalOutput raise,
  cases : ArrayView[Case],
  scorers : ArrayView[Scorer],
  dataset_name~ : String = "eval",
  normalizer? : &@moontest.Normalizer,
) -> Report raise {
  let rows : Array[EvalRow] = []
  for c in cases {
    let raw_out = target(c.input)
    let out = match normalizer {
      Some(norm) => { ..raw_out, output: norm.normalize_json(raw_out.output), }
      None => raw_out
    }
    let scores : Array[@moontest.Score] = []
    for sc in scorers {
      scores.push(sc(c, out))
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
/// Asynchronous evaluation runner supporting LLM-as-Judge and async targets.
pub async fn evaluate(
  target : async (Json) -> EvalOutput,
  cases : ArrayView[Case],
  scorers : ArrayView[AsyncScorer],
  dataset_name~ : String = "eval",
  normalizer? : &@moontest.Normalizer,
) -> Report {
  let rows : Array[EvalRow] = []
  for c in cases {
    let raw_out = target(c.input)
    let out = match normalizer {
      Some(norm) => { ..raw_out, output: norm.normalize_json(raw_out.output), }
      None => raw_out
    }
    let scores : Array[@moontest.Score] = []
    for sc in scorers {
      scores.push(sc(c, out))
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
/// Paired statistical comparison against a baseline `Report` using `@moonstat`.
pub fn Report::compare(
  self : Report,
  baseline : Report,
  alpha~ : Double = 0.05,
) -> RegressionSummary raise Refused {
  if self.rows.length() != baseline.rows.length() || self.rows.length() < 2 {
    raise Shape("paired compare requires identical row counts >= 2")
  }
  let metric_names : Array[String] = []
  for s in self.summaries {
    metric_names.push(s.name)
  }
  let items : Array[RegressionItem] = []
  for mname in metric_names {
    let cand_vals : Array[Double] = []
    let base_vals : Array[Double] = []
    for i = 0; i < self.rows.length(); i = i + 1 {
      let mut cv = 0.0
      let mut bv = 0.0
      for sc in self.rows[i].scores {
        if sc.name == mname {
          cv = sc.value
        }
      }
      for sc in baseline.rows[i].scores {
        if sc.name == mname {
          bv = sc.value
        }
      }
      cand_vals.push(cv)
      base_vals.push(bv)
    }
    let diffs : Array[Double] = []
    for i = 0; i < cand_vals.length(); i = i + 1 {
      diffs.push(cand_vals[i] - base_vals[i])
    }
    let base_mean = @moonstat.mean(base_vals[:]) catch {
      _ => raise Data("mean failed")
    }
    let cand_mean = @moonstat.mean(cand_vals[:]) catch {
      _ => raise Data("mean failed")
    }
    let tres = @moonstat.t_test_paired(
      cand_vals[:],
      base_vals[:],
      level=1.0 - alpha,
    ) catch {
      _ => raise Data("t_test_paired failed")
    }
    let ci = @moonstat.mean_ci(diffs[:], level=1.0 - alpha) catch {
      _ => raise Data("mean_ci failed")
    }
    items.push({
      metric: mname,
      baseline_mean: base_mean,
      candidate_mean: cand_mean,
      mean_delta: ci.estimate,
      t_stat: tres.stat,
      p_value: tres.p_value,
      ci_lower: ci.lower,
      ci_upper: ci.upper,
      significant: tres.p_value < alpha,
      improved: ci.estimate > 0.0,
    })
  }
  { alpha, items, }
}

///|
/// Build OpenTelemetry GenAI attributes for `@moontel` reporting.
pub fn Report::to_otel_attributes(
  self : Report,
  provider~ : String = "moonmuse",
  model~ : String = "eval",
) -> @meter.Attributes {
  let _ = self.dataset_name
  @moontel.gen_ai_client_attributes(
    provider~,
    operation="eval",
    request_model=model,
  )
}
