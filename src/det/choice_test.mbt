///|
test "numeric_close and any_reference scorers" {
  assert_true(@det.numeric_close(1.0000001, 1.0))
  assert_eq(@det.numeric_close(1.5, 1.0), false)
  let c = @det.any_reference(@det.exact_scorer(), [
    Json::string("NY"),
    Json::string("New York"),
  ])
  let s = c(
    @spec.Case::new("1", Json::string("city")),
    @spec.EvalOutput::new(Json::string("New York")),
  )
  assert_true(s.passed)
  assert_eq(s.value, 1.0)
}

///|
test "loglikelihood_acc, acc_norm, perplexity, bits_per_byte and calibration" {
  let lps = [-10.0, -4.0]
  let lens = [20, 2]
  // Raw favors shorter choice index 1; length-normalized favors choice index 0 (-0.5 > -2.0).
  assert_eq(@det.loglikelihood_acc(lps[:], 0), 0.0)
  assert_eq(@det.acc_norm(lps[:], lens[:], 0), 1.0)
  assert_true((@det.perplexity([-1.0, -1.0]) - @math.exp(1.0)).abs() < 1.0e-12)
  assert_true(@det.bits_per_byte([-@math.ln(2.0)], 1) > 0.999999)
  let ece = @det.ece_metric([1, 0, 1, 0][:], [0.9, 0.1, 0.8, 0.2][:])
  assert_true(ece >= 0.0 && ece <= 1.0)
  let brier = @det.brier_metric([1, 0, 1, 0][:], [1.0, 0.0, 1.0, 0.0][:])
  assert_true(brier.abs() < 1.0e-12)
}
