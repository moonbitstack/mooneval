///|
/// Convert a `mooneval.Dataset` into the shared `@moondata/dataset.CaseDataset`.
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
/// Construct a `mooneval.Dataset` from the shared `@moondata/dataset.CaseDataset`.
pub fn Dataset::from_case_dataset(
  name : String,
  ds : @dataset.CaseDataset,
) -> Dataset {
  let cases : Array[Case] = []
  for ec in ds.to_array() {
    let inp = @json.parse(ec.input) catch { _ => Json::string(ec.input) }
    let exp : @json.Json? = if ec.expected == "" {
      None
    } else {
      Some(@json.parse(ec.expected) catch { _ => Json::string(ec.expected) })
    }
    let steps : Array[@json.Json]? = if ec.reference_steps.length() == 0 {
      None
    } else {
      let arr : Array[@json.Json] = []
      for s in ec.reference_steps {
        arr.push(@json.parse(s) catch { _ => Json::string(s) })
      }
      Some(arr)
    }
    let meta : Map[String, @json.Json] = Map([])
    for kv in ec.meta {
      meta[kv.0] = @json.parse(kv.1) catch { _ => Json::string(kv.1) }
    }
    cases.push(
      Case::new(ec.id, inp, expected?=exp, reference_steps?=steps, meta~),
    )
  }
  Dataset::new(name, cases)
}

///|
/// Partition a `mooneval.Dataset` into `(train, val)` folds via `@moondata/split.k_fold`.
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
/// Compute interquartile mean with stratified bootstrap CI for `metric_name`
/// delegating directly to `@moonstat/metrics.iqm_bootstrap_ci`.
pub fn Report::iqm_ci(
  self : Report,
  metric_name : String,
  level~ : Double = 0.95,
  n_boot~ : Int32 = 200,
  seed~ : UInt64 = 42UL,
) -> (Double, Double, Double) {
  let vals : Array[Double] = []
  for row in self.rows {
    for sc in row.scores {
      if sc.name == metric_name {
        vals.push(sc.value)
      }
    }
  }
  if vals.length() == 0 {
    return (0.0, 0.0, 0.0)
  }
  let res = @stat_metrics.iqm_bootstrap_ci([vals], level~, n_boot~, seed~) catch {
    _ => return (0.0, 0.0, 0.0)
  }
  (res.iqm, res.ci.lower, res.ci.upper)
}
