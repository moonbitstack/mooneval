///|
test "score bounds, pass rates, split sizes and delta signs" {
  assert_eq(@laws.clamp_score_milli(-25), 0)
  assert_eq(@laws.clamp_score_milli(500), 500)
  assert_eq(@laws.clamp_score_milli(2500), 1000)
  assert_eq(@laws.pass_rate_milli(0, 5), 0)
  assert_eq(@laws.pass_rate_milli(3, 4), 750)
  assert_eq(@laws.pass_rate_milli(5, 5), 1000)
  assert_eq(@laws.sample_count_nonneg(0, 0), 0)
  assert_eq(@laws.sample_count_nonneg(12, 30), 42)
  assert_eq(@laws.train_split_size(100, 25), 75)
  assert_eq(@laws.train_split_size(10, 0), 10)
  assert_eq(@laws.delta_sign(800, 700), 1)
  assert_eq(@laws.delta_sign(700, 800), -1)
  assert_eq(@laws.delta_sign(700, 700), 0)
}
