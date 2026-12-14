---
name: mooneval
description: Offline and CI evaluation suite for AI agents and LLMs (datasets, deterministic/RAG/trajectory/LLM-as-Judge scorers, paired statistical regression testing with moonstat, and OTLP export via moontel).
---

# mooneval

Use `moonbitstack/mooneval` for reproducible agent and LLM regression evaluation.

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
