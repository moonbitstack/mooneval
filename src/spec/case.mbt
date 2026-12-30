///|
/// Re-exports `@moontest.Score` and `@moontest.Normalizer` so callers can use them through this package.
pub using @moontest {type Score, trait Normalizer}

///|
/// Error raised by dataset loading, evaluation summaries, baselines and report comparison.
#derive(Eq, @debug.Debug)
pub(all) suberror Refused {
  Data(String)
  Empty(String)
  Shape(String)
  ProviderErr(String)
  Budget(String)
  Mismatch(String)
}

///|
pub impl Show for Refused with fn output(self, logger) {
  match self {
    Data(m) => logger.write_string("Data(\{m})")
    Empty(m) => logger.write_string("Empty(\{m})")
    Shape(m) => logger.write_string("Shape(\{m})")
    ProviderErr(m) => logger.write_string("ProviderErr(\{m})")
    Budget(m) => logger.write_string("Budget(\{m})")
    Mismatch(m) => logger.write_string("Mismatch(\{m})")
  }
}

///|
/// Classify `Refused` errors into `@moonward.ErrorClass` for uniform resilience policies.
pub fn Refused::error_class(self : Refused) -> @moonward.ErrorClass {
  match self {
    ProviderErr(_) => @moonward.Broken
    Budget(_) => @moonward.Exceeded
    Data(_) | Empty(_) | Shape(_) | Mismatch(_) => @moonward.Refused
  }
}

///|
pub impl @moonward.ErrorClassified for Refused with fn error_class(self) {
  Refused::error_class(self)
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
    let j = @moonjson.loads(line, flavor=@moonjson.strict) catch {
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
/// Convert a `Dataset` into the shared `@moondata/dataset.CaseDataset`.
pub fn Dataset::to_case_dataset(self : Dataset) -> @dataset.CaseDataset {
  let out : Array[@dataset.EvalCase] = []
  for c in self.cases {
    let input_s = @moonjson.dumps(c.input)
    let exp_s = match c.expected {
      Some(e) => @moonjson.dumps(e)
      None => ""
    }
    let steps : Array[String] = match c.reference_steps {
      Some(rs) => {
        let arr : Array[String] = []
        for s in rs {
          arr.push(@moonjson.dumps(s))
        }
        arr
      }
      None => []
    }
    let meta : Map[String, String] = Map([])
    for kv in c.meta {
      meta[kv.0] = @moonjson.dumps(kv.1)
    }
    out.push(
      @dataset.EvalCase::new(c.id, input_s, exp_s, reference_steps=steps, meta~),
    )
  }
  @dataset.CaseDataset::new(out)
}

///|
/// Construct a `Dataset` from the shared `@moondata/dataset.CaseDataset`.
pub fn Dataset::from_case_dataset(
  name : String,
  ds : @dataset.CaseDataset,
) -> Dataset {
  let cases : Array[Case] = []
  for ec in ds.to_array() {
    let inp = @moonjson.loads(ec.input, flavor=@moonjson.strict) catch {
      _ => Json::string(ec.input)
    }
    let exp : @json.Json? = if ec.expected == "" {
      None
    } else {
      Some(
        @moonjson.loads(ec.expected, flavor=@moonjson.strict) catch {
          _ => Json::string(ec.expected)
        },
      )
    }
    let steps : Array[@json.Json]? = if ec.reference_steps.length() == 0 {
      None
    } else {
      let arr : Array[@json.Json] = []
      for s in ec.reference_steps {
        arr.push(
          @moonjson.loads(s, flavor=@moonjson.strict) catch {
            _ => Json::string(s)
          },
        )
      }
      Some(arr)
    }
    let meta : Map[String, @json.Json] = Map([])
    for kv in ec.meta {
      meta[kv.0] = @moonjson.loads(kv.1, flavor=@moonjson.strict) catch {
        _ => Json::string(kv.1)
      }
    }
    cases.push(
      Case::new(ec.id, inp, expected?=exp, reference_steps?=steps, meta~),
    )
  }
  Dataset::new(name, cases)
}

///|
/// Partition a `Dataset` into `(train, val)` folds via `@moondata/split.k_fold`.
pub fn Dataset::kfold_splits(
  self : Dataset,
  n_splits~ : Int32 = 3,
  seed~ : UInt64 = 42UL,
) -> Array[(Dataset, Dataset)] raise Refused {
  let folds = @split.k_fold(self.cases.length(), n_splits~, shuffle=true, seed~) catch {
    e => raise Data(e.message())
  }
  let out : Array[(Dataset, Dataset)] = []
  for f in folds {
    let tr : Array[Case] = []
    let va : Array[Case] = []
    for i in f.train {
      tr.push(self.cases[i])
    }
    for i in f.val {
      va.push(self.cases[i])
    }
    out.push(
      (
        Dataset::new(self.name + ":train", tr),
        Dataset::new(self.name + ":val", va),
      ),
    )
  }
  out
}

///|
/// Extract a plain text view of a JSON value without quotes for string values.
pub fn json_text(j : Json) -> String {
  match j {
    String(s) => s
    other => @moonjson.dumps(other)
  }
}

///|
/// Tokenize text into lowercase ASCII alphanumeric words.
pub fn tokenize_words(s : String) -> Array[String] {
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
