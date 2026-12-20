///|
fn assert_close(got : Double, want : Double, tol : Double) -> Unit {
  let diff = (got - want).abs()
  if diff > tol {
    abort("expected \{want}, got \{got} (diff=\{diff} > \{tol})")
  }
}

///|
test "differential parity vs scipy.stats 1.17.1: paired t-test, 95% CI and trajectory F1" {
  let base_vals = [0.72, 0.65, 0.80, 0.60, 0.75, 0.70]
  let cand_vals = [0.85, 0.78, 0.88, 0.74, 0.84, 0.81]
  let cases : Array[@mooneval.Case] = []
  for i = 0; i < 6; i = i + 1 {
    cases.push(@mooneval.Case::new("c\{i}", Json::number(i.to_double())))
  }
  fn score_from(arr : Array[Double]) -> @mooneval.Scorer {
    (c, _out) => {
      let idx = match c.input {
        Number(n, ..) => n.to_int()
        _ => 0
      }
      let v = arr[idx]
      { name: "acc", value: v, passed: v >= 0.75, reason: None, }
    }
  }
  let base_rep = @mooneval.evaluate_sync(
    _q => @mooneval.EvalOutput::new(Json::string("ok")),
    cases[:],
    [score_from(base_vals)],
    dataset_name="base",
  )
  let cand_rep = @mooneval.evaluate_sync(
    _q => @mooneval.EvalOutput::new(Json::string("ok")),
    cases[:],
    [score_from(cand_vals)],
    dataset_name="cand",
  )
  let cmp = cand_rep.compare(base_rep, alpha=0.05)
  assert_eq(cmp.items.length(), 1)
  let item = cmp.items[0]
  assert_close(item.mean_delta, 0.11333333333333334, 1.0e-9)
  assert_close(item.t_stat, 11.46139766187511, 1.0e-7)
  assert_close(item.p_value, 8.857901355595227e-05, 1.0e-7)
  assert_close(item.ci_lower, 0.08791473983946448, 1.0e-7)
  assert_close(item.ci_upper, 0.1387519268272022, 1.0e-7)
  assert_true(item.significant)
  assert_true(item.improved)

  // Trajectory F1 parity
  let tc = @mooneval.Case::new("t1", Json::string("q"), reference_steps=[
    Json::string("search"),
    Json::string("read"),
    Json::string("write"),
  ])
  let tout = @mooneval.EvalOutput::new(Json::string("done"), trajectory=[
    Json::string("search"),
    Json::string("grep"),
    Json::string("read"),
    Json::string("summarize"),
  ])
  let trep = @mooneval.evaluate_sync(_q => tout, [tc][:], [
    @mooneval.trajectory_match_scorer(ordered=false),
  ])
  assert_close(trep.summaries[0].mean, 0.5714285714285715, 1.0e-9)
}

///|
test "datasets jsonl/csv, normalizers, rag scorers and cassette" {
  let jsonl =
    #|{"id":"1","input":"Capital of Japan?","expected":"Tokyo","context":["Tokyo is the capital of Japan."],"meta":{}}
    #|{"id":"2","input":"2+2","expected":"4","context":["2+2 equals 4"],"meta":{}}
  let ds = @mooneval.Dataset::from_jsonl("qa", jsonl)
  assert_eq(ds.cases.length(), 2)
  let csv = ds.to_csv()
  let ds2 = @mooneval.Dataset::from_csv("qa2", csv)
  assert_eq(ds2.cases.length(), 2)

  let norm = @moontest.scrub_dynamic()
  let rep = @mooneval.evaluate_sync(
    q => {
      @mooneval.EvalOutput::new(
        match q {
          String(s) if s.contains("Japan") => Json::string("Tokyo")
          _ => Json::string("4")
        },
      )
    },
    ds.cases[:],
    [
      @mooneval.normalized_scorer(norm),
      @mooneval.rag_faithfulness_scorer(),
      @mooneval.rag_relevance_scorer(),
    ],
  )
  assert_eq(rep.summaries.length(), 3)
  assert_eq(rep.summaries[0].passed, 2)
}

///|
test "moondata CaseDataset roundtrip, kfold_splits and Report::iqm_ci" {
  let cases = [
    @mooneval.Case::new("1", Json::string("a"), expected=Json::string("x")),
    @mooneval.Case::new("2", Json::string("b"), expected=Json::string("y")),
    @mooneval.Case::new("3", Json::string("c"), expected=Json::string("z")),
    @mooneval.Case::new("4", Json::string("d"), expected=Json::string("w")),
  ]
  let ds = @mooneval.Dataset::new("bench", cases)
  let shared = ds.to_case_dataset()
  assert_eq(shared.length(), 4)
  let back = @mooneval.Dataset::from_case_dataset("bench_back", shared)
  assert_eq(back.cases.length(), 4)
  assert_eq(back.cases[0].id, "1")

  let folds = ds.kfold_splits(n_splits=2, seed=7UL)
  assert_eq(folds.length(), 2)
  assert_eq(folds[0].0.cases.length() + folds[0].1.cases.length(), 4)

  let rep = @mooneval.evaluate_sync(
    q => {
      @mooneval.EvalOutput::new(
        match q {
          String("a") => Json::string("x")
          String("b") => Json::string("y")
          _ => Json::string("wrong")
        },
      )
    },
    ds.cases[:],
    [@mooneval.exact_scorer()],
  )
  let (iqm, lo, hi) = rep.iqm_ci("exact")
  assert_true(iqm >= 0.0 && lo <= hi)
}
