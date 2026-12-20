# mooneval

Offline and CI evaluation suite for AI agents and LLMs in MoonBit (`moontest` `Score`/`Normalizer`/`Cassette`, `moonmuse` LLM-as-Judge, `moonstat` paired statistical regression testing, and `moontel` OTLP GenAI attributes).

## Packages

| Package | Responsibility |
| :---: | :--- |
| `mooneval` | `Case`, `EvalOutput`, `Dataset` (JSONL/CSV + fingerprint + `CaseDataset` / `k_fold` bridge), 9 built-in scorers, `evaluate`/`evaluate_sync`, `Report::compare` (`moonstat`), `Report::iqm_ci` (`moonstat/metrics`), `to_otel_attributes` (`moontel`) |
| `cli` | Shared command-line specification and runner (`cli_spec`, `run_cli`) via `mooncli` |
| `cmd/mooneval`, `cmd/meval`, `cmd/mev` | Three-tier CLI executable entry points delegating to `mooneval/cli` |
| `laws` | Formally proved score bounds, pass-rate and dataset split invariants (`moon prove`) |

## Quick Start

```mbt
test "readme quick start" {
  let cases = [
    @mooneval.Case::new("c1", Json::string("ping"), expected=Json::string("pong")),
  ]
  let rep = @mooneval.evaluate_sync(
    _q => @mooneval.EvalOutput::new(Json::string("pong")),
    cases[:],
    [@mooneval.exact_scorer(), @mooneval.contains_scorer()],
  )
  assert_eq(rep.summaries[0].passed, 1)
}
```

## Consistency

| Metric / Test | Reference | Max Error |
| :---: | :---: | :---: |
| `Report::compare` (`mean_delta`) | `scipy.stats 1.17.1` | `< 1e-9` |
| `Report::compare` (`t_stat`, `p_value`, 95% CI) | `scipy.stats 1.17.1` | `< 1e-7` |
| `trajectory_match_scorer` (F1) | Analytical reference | `< 1e-9` |

## Conformance

- Retrieval/classification metrics, statistical bootstrap/McNemar/Wilcoxon tests, and LLM-as-judge calibration proved in `src/laws` (`moon prove src/laws`) and cross-checked against `scipy.stats` (`scripts/verify_eval_ref.py`).

## Licence

Apache-2.0. See [LICENSE](LICENSE).
