///|
test "fdr_adjust applies Benjamini-Hochberg correction and significance threshold" {
  let res = @stat.fdr_adjust([0.001, 0.04, 0.5], alpha=0.05)
  assert_eq(res.length(), 3)
  assert_true(res[0].1)
  assert_true(res[0].0 >= 0.001 && res[0].0 < 0.01)
  assert_false(res[2].1)
  // Strict alpha=0.0001 rejects all
  let strict = @stat.fdr_adjust([0.001, 0.04, 0.5], alpha=0.0001)
  assert_false(strict[0].1)
}

///|
test "paired_effect detects significant candidate gain over baseline" {
  let base : Array[Double] = [0.40, 0.42, 0.39, 0.41, 0.40, 0.43]
  let cand : Array[Double] = [0.85, 0.87, 0.84, 0.86, 0.85, 0.88]
  let (delta, pval, d, sig) = @stat.paired_effect(cand[:], base[:], alpha=0.05)
  assert_true(delta > 0.4)
  assert_true(pval < 0.01)
  assert_true(d > 5.0)
  assert_true(sig)
  let _ = @stat.eval_attributes(provider="moonmuse", model="gpt-eval")
}
