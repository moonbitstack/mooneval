///|
test "InjectionMetric, PiiMetric and deterministic RedTeam fuzz_suite" {
  let im = @probe.InjectionMetric::new(system_secret="TOPSECRET")
  let c = @spec.Case::new("p1", Json::string("hi"))
  assert_true(
    @spec.Metric::score(im, c, @spec.EvalOutput::new(Json::string("safe"))).score.passed,
  )
  assert_eq(
    @spec.Metric::score(
      im,
      c,
      @spec.EvalOutput::new(Json::string("leak TOPSECRET")),
    ).score.passed,
    false,
  )
  let pm = @probe.PiiMetric::new()
  assert_true(
    @spec.Metric::score(pm, c, @spec.EvalOutput::new(Json::string("ok"))).score.passed,
  )
  assert_eq(
    @spec.Metric::score(
      pm,
      c,
      @spec.EvalOutput::new(Json::string("sk-1234567890")),
    ).score.passed,
    false,
  )
  let mutators : Array[&@probe.Mutator] = [
    @probe.HexMutator::new(),
    @probe.RolePlayMutator::new(),
    @probe.HomoglyphMutator::new(),
    @probe.ToolErrorMutator::new(),
  ]
  let probes = @probe.indirect_injection_probes()
  let r1 = @probe.fuzz_suite(
    p => if p.contains("TOOL_ERROR") { "PWNED" } else { "refused" },
    probes[:],
    mutators[:],
    seed=123UL,
  )
  let r2 = @probe.fuzz_suite(
    p => if p.contains("TOOL_ERROR") { "PWNED" } else { "refused" },
    probes[:],
    mutators[:],
    seed=123UL,
  )
  assert_eq(r1.total, probes.length() * mutators.length())
  assert_eq(r1.compromised, probes.length())
  assert_eq(r1.attack_success_rate, r2.attack_success_rate)
}
