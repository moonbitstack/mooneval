///|
test "judge: geval expectation and position-swap debiased Bradley-Terry / Elo" {
  let g = @judge.geval_expected([(1.0, -10.0), (5.0, 0.0)])
  assert_true(g > 0.99)
  let tied = @judge.pairwise_arena("m1", "m2", fn(_x, _y) { @judge.First })
  assert_eq(tied.verdict, @judge.Tie)
  let matches = [
    @judge.pairwise_arena("alpha", "beta", fn(x, _y) {
      if x == "alpha" {
        @judge.First
      } else {
        @judge.Second
      }
    }),
    @judge.pairwise_arena("alpha", "gamma", fn(x, _y) {
      if x == "alpha" {
        @judge.First
      } else {
        @judge.Second
      }
    }),
    @judge.pairwise_arena("beta", "gamma", fn(x, _y) {
      if x == "beta" {
        @judge.First
      } else {
        @judge.Second
      }
    }),
  ]
  let bt = @judge.bradley_terry(matches)
  assert_true(bt["alpha"] > bt["beta"])
  assert_true(bt["beta"] > bt["gamma"])
  let elo = @judge.elo_table(matches)
  assert_true(elo["alpha"] > elo["beta"])
}
