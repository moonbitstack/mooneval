///|
test "EvalBaseline capture, JSON roundtrip, pass, regression and fingerprint mismatch" {
  let c1 = @spec.Case::new("1", Json::string("a"), expected=Json::string("a"))
  let c2 = @spec.Case::new("2", Json::string("b"), expected=Json::string("b"))
  let base_rep = @spec.evaluate_sync(
    q => @spec.EvalOutput::new(q, tokens=10, latency_us=5.0),
    [c1, c2][:],
    [(_, _) => { name: "acc", value: 0.9, passed: true, reason: None, }],
    dataset_name="gate",
  )
  let base = @stat.EvalBaseline::capture(base_rep, max_drop=0.05, max_tokens=50)
  let raw = base.to_json_str()
  let loaded = @stat.EvalBaseline::from_json_str(raw)
  assert_eq(loaded.fingerprint, base.fingerprint)
  let ok = loaded.verify(base_rep)
  assert_true(ok.passed)

  let bad_rep = @spec.evaluate_sync(
    q => @spec.EvalOutput::new(q, tokens=100, latency_us=5.0),
    [c1, c2][:],
    [(_, _) => { name: "acc", value: 0.5, passed: false, reason: None, }],
    dataset_name="gate",
  )
  let fail = loaded.verify(bad_rep)
  assert_eq(fail.passed, false)
  assert_eq(fail.budget_ok, false)
  assert_true(fail.failures.length() >= 2)

  let other_rep = @spec.evaluate_sync(
    q => @spec.EvalOutput::new(q),
    [c1][:],
    [(_, _) => { name: "acc", value: 1.0, passed: true, reason: None, }],
    dataset_name="other",
  )
  let mismatched = try {
    let _ = loaded.verify(other_rep)
    false
  } catch {
    @spec.Mismatch(_) => true
    _ => false
  }
  assert_true(mismatched)
}

///|
test "welch_test, wilcoxon_test, iqm_summary and mcnemar_test" {
  let a = [0.9, 0.88, 0.92, 0.91, 0.89, 0.93]
  let b = [0.5, 0.52, 0.48, 0.51, 0.49, 0.53]
  let (delta, _, _, sig) = @stat.welch_test(a[:], b[:])
  assert_true(delta > 0.35 && sig)
  let (_, _, w_sig) = @stat.wilcoxon_test(a[:], b[:])
  assert_true(w_sig)
  let (iqm, lo, hi) = @stat.iqm_summary(a[:], n_boot=60)
  assert_true(iqm > 0.85 && lo <= hi)
  let (_, _, m_sig) = @stat.mcnemar_test(
    [true, true, true, true, true, true, true, true, true, true][:],
    [false, false, false, false, false, false, false, false, false, false][:],
  )
  assert_true(m_sig)
}
