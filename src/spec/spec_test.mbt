///|
test "EvalConfig resolves Preset < Config < Flat via moonknob" {
  let base = @spec.EvalConfig::resolve(
    concurrency=4,
    token_budget=500,
    alpha=0.01,
  )
  let merged = @spec.EvalConfig::resolve(
    config=base,
    concurrency=8,
    fail_fast=true,
  )
  assert_eq(merged.concurrency, 8)
  assert_eq(merged.token_budget, 500)
  assert_eq(merged.alpha, 0.01)
  assert_true(merged.fail_fast)
  assert_eq(@spec.Refused::ProviderErr("x").error_class(), @moonward.Broken)
  assert_eq(@spec.Refused::Budget("x").error_class(), @moonward.Exceeded)
  assert_eq(@spec.Refused::Mismatch("x").error_class(), @moonward.Refused)
}

///|
test "open Metric algebra: FnMetric, weighted_all and min_gate" {
  let m1 = @spec.FnMetric::of("m1", (_c, _o) => {
    name: "m1",
    value: 0.8,
    passed: true,
    reason: None,
  })
  let m2 = @spec.FnMetric::of("m2", (_c, _o) => {
    name: "m2",
    value: 0.4,
    passed: false,
    reason: Some("low"),
  })
  let w = @spec.weighted_all(
    [(3.0, m1), (1.0, m2)],
    threshold=0.65,
    name="combo",
  )
  let g = @spec.min_gate([m1, m2], name="strict_gate")
  let c = @spec.Case::new("1", Json::string("q"))
  let ms : Array[&@spec.Metric] = [w, g]
  let rep = @spec.evaluate_metrics(
    _ => @spec.EvalOutput::new(Json::string("a"), tokens=10, latency_us=5.0),
    [c][:],
    ms[:],
    dataset_name="alg",
  )
  assert_eq(rep.summaries.length(), 2)
  assert_true((rep.summary("combo").unwrap().mean - 0.7).abs() < 1.0e-12)
  assert_true(rep.summary("combo").unwrap().passed == 1)
  assert_true((rep.summary("strict_gate").unwrap().mean - 0.4).abs() < 1.0e-12)
  assert_eq(rep.summary("strict_gate").unwrap().passed, 0)
  assert_true(rep.to_markdown().contains("| :--: |"))
  assert_true(rep.to_ndjson().contains("\"case_id\":\"1\""))
  assert_true(rep.to_csv().contains("metric,count,passed"))
}

///|
test "pareto_frontier keeps only non-dominated points" {
  let pts : Array[(String, Double, Int32, Double)] = [
    ("fast_cheap", 0.8, 100, 10.0),
    ("dominated", 0.7, 200, 20.0),
    ("accurate_slow", 0.95, 500, 50.0),
  ]
  let front = @spec.pareto_frontier(pts[:])
  assert_eq(front, ["fast_cheap", "accurate_slow"])
}
