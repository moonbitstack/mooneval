///|
/// A case specification for the browser bench: metadata plus the baseline
/// output and the patched candidate output used when its switch is on.
priv struct DemoSpec {
  id : String
  input : String
  expected : String
  context : String
  reference_steps : Array[String]
  base_answer : String
  fix_answer : String
  base_steps : Array[String]
  fix_steps : Array[String]
}

///|
fn demo_specs() -> Array[DemoSpec] {
  [
    {
      id: "c1",
      input: "Which targets does the module compile to?",
      expected: "wasm wasm-gc js native",
      context: "The module compiles to wasm wasm-gc js and native targets.",
      reference_steps: ["search", "read"],
      base_answer: "module targets legacy",
      fix_answer: "module wasm native js targets",
      base_steps: ["search"],
      fix_steps: ["search", "read"],
    },
    {
      id: "c2",
      input: "How is the dataset fingerprint computed?",
      expected: "fnv1a 64 over serialized cases",
      context: "The fingerprint is an fnv1a 64 hash over serialized cases computed in order.",
      reference_steps: ["read", "hash"],
      base_answer: "fingerprint uses sha256 checksums",
      fix_answer: "fingerprint is fnv1a hash over cases",
      base_steps: ["read"],
      fix_steps: ["read", "hash"],
    },
    {
      id: "c3",
      input: "Which scorer checks grounding in retrieved context?",
      expected: "rag_faithfulness",
      context: "The rag_faithfulness scorer measures the fraction of answer words present in retrieved context.",
      reference_steps: ["search", "score", "report"],
      base_answer: "rag_relevance checks answer length against context",
      fix_answer: "the faithfulness scorer measures answer words in context",
      base_steps: ["search", "score"],
      fix_steps: ["search", "score", "report"],
    },
    {
      id: "c4",
      input: "What does the paired comparison return?",
      expected: "t statistic p value and confidence interval",
      context: "Report compare runs a paired t-test and returns t statistic p value and confidence interval.",
      reference_steps: ["load", "eval", "compare"],
      base_answer: "returns sample mean and standard deviation only",
      fix_answer: "returns paired t statistic p value and confidence interval",
      base_steps: ["load"],
      fix_steps: ["load", "eval", "compare"],
    },
    {
      id: "c5",
      input: "How are CSV datasets loaded?",
      expected: "from_csv input column",
      context: "CSV datasets need an input column and accept optional id and expected columns.",
      reference_steps: ["open", "parse"],
      base_answer: "CSV loader requires header and expected column",
      fix_answer: "CSV datasets need input column and optional expected columns",
      base_steps: ["open", "validate"],
      fix_steps: ["open", "parse"],
    },
    {
      id: "c6",
      input: "Which attributes are exported for telemetry?",
      expected: "GenAI client attributes",
      context: "Reports export GenAI client attributes with provider operation eval and request model fields.",
      reference_steps: ["evaluate", "export", "emit"],
      base_answer: "reports emit custom json metrics",
      fix_answer: "reports export genai client attributes with provider operation eval",
      base_steps: ["evaluate", "export"],
      fix_steps: ["evaluate", "export", "emit"],
    },
  ]
}

///|
fn stdout(reason : String) -> Json {
  Json::object(Map([("error", Json::string(reason))]))
}

///|
fn eval_failed(reason : String) -> String {
  stdout(reason).stringify()
}

///|
fn score_steps(steps : Array[String]) -> Array[Json] {
  let out : Array[Json] = []
  for s in steps {
    out.push(Json::string(s))
  }
  out
}

///|
/// Runs the browser bench through the real evaluation engine: six cases are
/// scored with the RAG faithfulness and trajectory match scorers for a baseline
/// target and a candidate target, then compared with a paired t-test at
/// `alpha`. `fixes` is a six-character `0`/`1` string selecting, per case,
/// whether the candidate carries the patched answer and trajectory. Returns a
/// JSON object with case metadata, both reports and the regression summary.
#export_name("demo_evaluate")
pub fn demo_evaluate(alpha : Double, fixes : String) -> String {
  if !(alpha > 0.0 && alpha < 1.0) {
    return eval_failed("alpha must be between 0 and 1")
  }
  let specs = demo_specs()
  let cases : Array[@mooneval.Case] = []
  let base_map : Map[String, @mooneval.EvalOutput] = Map([])
  let cand_map : Map[String, @mooneval.EvalOutput] = Map([])
  let meta : Array[Json] = []
  for i = 0; i < specs.length(); i = i + 1 {
    let s = specs[i]
    let ref_json = score_steps(s.reference_steps)
    let c = @mooneval.Case::new(
      s.id,
      Json::string(s.input),
      expected=Json::string(s.expected),
      reference_steps=ref_json,
      context=[s.context],
    )
    cases.push(c)
    let fixed = i < fixes.length() && fixes[i] == '1'
    let base_out = @mooneval.EvalOutput::new(
      Json::string(s.base_answer),
      trajectory=score_steps(s.base_steps),
      tokens=18 + i * 3,
      latency_us=8200.0 + i.to_double() * 410.0,
    )
    let cand_out = if fixed {
      @mooneval.EvalOutput::new(
        Json::string(s.fix_answer),
        trajectory=score_steps(s.fix_steps),
        tokens=22 + i * 3,
        latency_us=6900.0 + i.to_double() * 380.0,
      )
    } else {
      base_out
    }
    base_map[s.input] = base_out
    cand_map[s.input] = cand_out
    meta.push(
      Json::object(
        Map([
          ("id", Json::string(s.id)),
          ("input", Json::string(s.input)),
          ("expected", Json::string(s.expected)),
          ("reference_steps", Json::array(ref_json)),
          ("context", Json::array([Json::string(s.context)])),
          (
            "baseline",
            {
              "output": Json::string(s.base_answer),
              "trajectory": score_steps(s.base_steps),
            },
          ),
          (
            "candidate",
            {
              "output": Json::string(s.fix_answer),
              "trajectory": score_steps(s.fix_steps),
            },
          ),
          ("fixed", Json::boolean(fixed)),
        ]),
      ),
    )
  }
  let scorers : Array[@mooneval.Scorer] = [
    @mooneval.rag_faithfulness_scorer(),
    @mooneval.trajectory_match_scorer(ordered=false),
  ]
  let base_rep = @mooneval.evaluate_sync(
    q => {
      match q {
        String(key) =>
          match base_map.get(key) {
            Some(out) => out
            None =>
              @mooneval.EvalOutput::new(
                Json::string(""),
                tokens=0,
                latency_us=0.0,
              )
          }
        _ =>
          @mooneval.EvalOutput::new(Json::string(""), tokens=0, latency_us=0.0)
      }
    },
    cases[:],
    scorers[:],
    dataset_name="baseline",
  ) catch {
    _ => return eval_failed("baseline evaluation failed")
  }
  let cand_rep = @mooneval.evaluate_sync(
    q => {
      match q {
        String(key) =>
          match cand_map.get(key) {
            Some(out) => out
            None =>
              @mooneval.EvalOutput::new(
                Json::string(""),
                tokens=0,
                latency_us=0.0,
              )
          }
        _ =>
          @mooneval.EvalOutput::new(Json::string(""), tokens=0, latency_us=0.0)
      }
    },
    cases[:],
    scorers[:],
    dataset_name="candidate",
  ) catch {
    _ => return eval_failed("candidate evaluation failed")
  }
  let regression : Json = @json.ToJson::to_json(
    cand_rep.compare(base_rep, alpha~),
  ) catch {
    _ => Json::null()
  }
  let out : Json = {
    "alpha": Json::number(alpha),
    "cases": Json::array(meta),
    "baseline": @json.ToJson::to_json(base_rep),
    "candidate": @json.ToJson::to_json(cand_rep),
    "regression": regression,
  }
  out.stringify()
}
