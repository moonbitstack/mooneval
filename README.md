<p align="center">
  <img src="docs/assets/logo.svg" alt="mooneval mark" width="84" height="84">
</p>

<h3 align="center">mooneval</h3>

<p align="center"><strong>Measure the difference, not the noise.</strong><br>
Offline and CI regression evaluation for AI agents and LLMs in MoonBit.</p>

<p align="center">
  <a href="https://moonbitstack.github.io/mooneval/">Home</a> &nbsp;&middot;&nbsp;
  <a href="https://moonbitstack.github.io/mooneval/guide.html">Guide</a> &nbsp;&middot;&nbsp;
  <a href="https://moonbitstack.github.io/mooneval/api.html">API</a> &nbsp;&middot;&nbsp;
  <a href="https://mooncakes.io/docs/moonbitstack/mooneval">Mooncakes</a>
</p>

---

`moonbitstack/mooneval` evaluates agent and LLM runs offline and in CI. It loads fingerprinted datasets, scores every case with deterministic, trajectory, RAG or model-judge scorers, and compares a candidate report against a baseline with a paired t-test and a confidence interval.

- **Datasets** — `Case` and `Dataset` with JSONL/CSV loading, FNV-1a 64 fingerprints, a shared case-dataset bridge and deterministic k-fold splits.
- **Nine scorers** — exact, normalized, JSON field, contains, cosine similarity, trajectory F1, RAG faithfulness, RAG relevance and LLM-as-Judge with deterministic cassette replay.
- **Runners** — `evaluate_sync` and async `evaluate`, returning per-case rows and per-metric summaries.
- **Regression verdicts** — `Report::compare` returns delta, t statistic, p value, confidence bounds and significance flags per metric; `Report::iqm_ci` adds an interquartile mean with bootstrap interval.
- **Observability** — `Report::to_otel_attributes` builds GenAI OTLP attributes through `moontel`.
- **Focused subpackages** — curation, deterministic text and schema metrics, pairwise judges, safety probes, RAG checks, statistics and trajectories.
- **Targets** — `wasm`, `wasm-gc`, `js` and `native`.

## Packages

| Package | Role |
| :---: | :--- |
| `moonbitstack/mooneval` | Core types, datasets, nine scorers, runners, reports and OTLP attributes |
| `moonbitstack/mooneval/cli` | Shared command-line specification and runner via `mooncli` |
| `moonbitstack/mooneval/cmd/mooneval`, `cmd/meval`, `cmd/mev` | Three executable entry points delegating to `mooneval/cli` |
| `moonbitstack/mooneval/curate` | Coreset selection, uniqueness, hardness, mistakenness and near-duplicate detection |
| `moonbitstack/mooneval/det` | Token F1, ROUGE-L, BLEU, edit similarity, pass@k, regex checks, JSON Pointer and schema faults |
| `moonbitstack/mooneval/judge` | Position-swapped pairwise arena, Bradley-Terry, Elo and G-Eval expected score |
| `moonbitstack/mooneval/probe` | Prompt-injection probes, PII leak hits, refusal consistency and sycophancy rate |
| `moonbitstack/mooneval/rag` | Claim splitting, unsupported-claim detection, citation precision and noise sensitivity |
| `moonbitstack/mooneval/stat` | Paired effects with confidence bounds, FDR adjustment and evaluation attributes |
| `moonbitstack/mooneval/traj` | Step efficiency, first failed step and transition checks |
| `moonbitstack/mooneval/laws` | Proved integer helpers for score bounds, pass rates, splits, efficiency and delta signs |

## Install

```sh
moon add moonbitstack/mooneval
```

```mbt
import {
  "moonbitstack/mooneval",
}
```

## Quick start

```mbt
test "readme quick start" {
  let cases = [
    @mooneval.Case::new("c1", Json::string("ping"), expected=Json::string("pong")),
    @mooneval.Case::new("c2", Json::string("2+2"), expected=Json::string("4")),
  ]
  let report = @mooneval.evaluate_sync(
    input => {
      match input {
        String(s) if s == "ping" => @mooneval.EvalOutput::new(Json::string("pong"))
        _ => @mooneval.EvalOutput::new(Json::string("4"))
      }
    },
    cases[:],
    [@mooneval.exact_scorer()],
    dataset_name="ping-check",
  )
  assert_eq(report.rows.length(), 2)
  assert_eq(report.summaries[0].passed, 2)
  assert_eq(report.summaries[0].mean, 1.0)
}
```

## Datasets

```mbt
test "readme datasets" {
  let csv = "input,expected\n2+2,4\n3+3,6\n4+4,8\n5+5,10\n"
  let dataset = @mooneval.Dataset::from_csv("quiz", csv)
  assert_eq(dataset.cases.length(), 4)
  assert_eq(dataset.cases[0].id, "row-0")
  assert_eq(dataset.fingerprint.contains("fnv1a64-"), true)
  let folds = dataset.kfold_splits(n_splits=2, seed=42UL)
  assert_eq(folds.length(), 2)
  let (train, val) = folds[0]
  assert_eq(train.cases.length() + val.cases.length(), 4)
}
```

`Dataset::from_jsonl` parses one strict JSON `Case` object per non-empty line. `Dataset::to_csv` serializes `id`, `input` and `expected` columns. Malformed input raises `Refused`. `Dataset::to_case_dataset` and `Dataset::from_case_dataset` exchange data with the shared case-dataset representation, and `Dataset::kfold_splits` returns deterministic train/validation folds.

## Scorers

| Scorer | What it measures | Passes when |
| :--- | :--- | :--- |
| `exact_scorer` | Expected JSON equals output JSON | literal equality |
| `normalized_scorer` | Equivalence through a `@moontest.Normalizer` | normalizer says equivalent |
| `json_field_scorer` | One named field of an object answer | field values equal |
| `contains_scorer` | Output text contains expected text | substring present |
| `cosine_sim_scorer` | Bag-of-words cosine similarity | `value >= threshold` (0.5) |
| `trajectory_match_scorer` | Tool-step F1 against `reference_steps` | `F1 >= threshold` (0.5) |
| `rag_faithfulness_scorer` | Answer tokens grounded in context | `value >= threshold` (0.5) |
| `rag_relevance_scorer` | Query terms covered by context | `value >= threshold` (0.5) |
| `llm_judge_scorer` | Rubric score from a `@moonmuse.Provider` | `value >= threshold` (0.7) |

Trajectory matching runs unordered by default; `ordered=true` uses longest-common-subsequence F1. RAG scorers read `out.context`, falling back to `case.context`. `llm_judge_scorer` accepts a `@moontest/diff.Cassette` for deterministic replay of judge replies.

## Compare against a baseline

```mbt
test "readme compare" {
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
    dataset_name="baseline",
  )
  let candidate = @mooneval.evaluate_sync(
    _q => @mooneval.EvalOutput::new(Json::string("ok")),
    cases[:],
    [scorer_with([0.85, 0.78, 0.88, 0.81])],
    dataset_name="candidate",
  )
  let summary = candidate.compare(baseline, alpha=0.05)
  let item = summary.items[0]
  assert_eq(item.metric, "accuracy")
  assert_eq(item.significant, true)
  assert_eq(item.improved, true)
  assert_eq(item.ci_lower < item.mean_delta, true)
  assert_eq(item.mean_delta < item.ci_upper, true)
  let iqm = candidate.iqm_ci("accuracy")
  assert_eq(iqm.1 <= iqm.0, true)
  assert_eq(iqm.0 <= iqm.2, true)
}
```

Both reports must have the same number of rows and at least two rows; otherwise `compare` raises `Refused::Shape`. Each `RegressionItem` carries `baseline_mean`, `candidate_mean`, `mean_delta`, `t_stat`, `p_value`, `ci_lower`, `ci_upper`, `significant` and `improved`. `Report::iqm_ci` returns `(iqm, ci_lower, ci_upper)`.

## Command line

```sh
moon run src/cmd/mooneval -- --dataset demo
moon run src/cmd/meval -- --dataset demo
moon run src/cmd/mev -- --dataset demo
```

## Conformance

Every commit runs the CI workflow across `ubuntu-26.04`, `macos-26`, and `windows-2025`:

- `moon check --target all --deny-warn`, `moon build --target all`, and `moon test --target all`
- Formal proofs in `src/laws` verified with `moon prove src/laws` (Z3)
- Reference conformance via `scripts/verify_eval_ref.py` comparing paired t-test, confidence interval, and trajectory F1 outputs against `numpy` and `scipy.stats`
- Executable examples, `scripts/check_snippets.py`, `scripts/check_site.py`, `agentskills validate` on `docs/skills/*`, `moon fmt`, and `moon info --target all`
- Black-box browser E2E suite in `e2e/` against the compiled JS engine (`src/examples/browser`)

## Licence

Apache-2.0. See [LICENSE](LICENSE).
