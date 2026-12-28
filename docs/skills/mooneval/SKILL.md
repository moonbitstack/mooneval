---
name: mooneval
description: "Offline and CI evaluation for AI agents and LLMs: datasets, deterministic/RAG/trajectory/LLM-as-Judge scorers, paired regression testing, OTLP attributes and curation utilities."
---

# mooneval

Use `moonbitstack/mooneval` for reproducible agent and LLM regression evaluation. Import `moonbitstack/mooneval`; the module also ships `cli`, `rag`, `traj`, `det`, `judge`, `probe`, `curate`, `stat` and `laws` subpackages.

## First evaluation

```mbt
test "skill eval quick start" {
  let cases = [
    @mooneval.Case::new("c1", Json::string("capital of France?"), expected=Json::string("Paris")),
  ]
  let out = @mooneval.EvalOutput::new(Json::string("Paris"))
  let report = @mooneval.evaluate_sync(
    _q => out,
    cases[:],
    [@mooneval.exact_scorer()],
  )
  assert_eq(report.summaries[0].passed, 1)
}
```

## Datasets

```mbt
test "skill eval dataset" {
  let ds = @mooneval.Dataset::from_jsonl(
    "qa",
    #|{"id":"1","input":"2+2","expected":"4","context":[],"meta":{}}
  )
  assert_eq(ds.cases.length(), 1)
  assert_eq(ds.cases[0].id, "1")
  assert_eq(ds.fingerprint.contains("fnv1a64-"), true)
}
```

## Regression comparison

```mbt
test "skill eval compare" {
  let cases = [
    @mooneval.Case::new("c1", Json::string("a")),
    @mooneval.Case::new("c2", Json::string("b")),
    @mooneval.Case::new("c3", Json::string("c")),
    @mooneval.Case::new("c4", Json::string("d")),
  ]
  let scorer_with = fn(values : Array[Double]) -> @mooneval.Scorer {
    (c, _out) => {
      let idx = match c.input {
        String(s) if s == "a" => 0
        String(s) if s == "b" => 1
        String(s) if s == "c" => 2
        _ => 3
      }
      { name: "accuracy", value: values[idx], passed: values[idx] >= 0.8, reason: None }
    }
  }
  let baseline = @mooneval.evaluate_sync(
    _q => @mooneval.EvalOutput::new(Json::string("ok")),
    cases[:],
    [scorer_with([0.72, 0.65, 0.80, 0.70])],
  )
  let candidate = @mooneval.evaluate_sync(
    _q => @mooneval.EvalOutput::new(Json::string("ok")),
    cases[:],
    [scorer_with([0.85, 0.78, 0.88, 0.81])],
  )
  let item = candidate.compare(baseline, alpha=0.05).items[0]
  assert_eq(item.significant, true)
  assert_eq(item.improved, true)
}
```

## CLI

`moonbitstack/mooneval/cli` exposes `cli_spec(bin_name~)` and `run_cli(argv, bin_name~)` backing the three executable entry points `mooneval`, `meval`, and `mev` (`src/cmd/{mooneval,meval,mev}`):

- `--dataset <name>` (`-d`) — run evaluation and print JSON report via `@moonjson.dumps`
- `--help` / `--version` — print usage or the module version

## Rules of thumb

- `evaluate_sync` takes synchronous scorers; `evaluate` takes async scorers such as `llm_judge_scorer`.
- `Report::compare` pairs rows by position and requires equal row counts of at least two; use matching `alpha` when comparing reports from different experiments.
- RAG scorers prefer `EvalOutput.context` when non-empty, otherwise `Case.context`.
- `Dataset::from_csv` turns cells into strings; an empty `expected` cell becomes `None`.
- Use `Dataset::kfold_splits` for deterministic cross-validation folds and `Report::iqm_ci` for bootstrap IQM intervals.
- The package compiles for `wasm`, `wasm-gc`, `js` and `native`; do not add `supported_targets` to `moon.mod`.
