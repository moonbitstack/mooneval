///|
test "bradley_terry_ci, elo_ci and length_controlled_win_rate" {
  let matches : Array[@judge.Match] = [
    { a: "A", b: "B", verdict: First, },
    { a: "A", b: "B", verdict: First, },
    { a: "A", b: "B", verdict: First, },
    { a: "B", b: "A", verdict: Second, },
    { a: "A", b: "C", verdict: First, },
    { a: "B", b: "C", verdict: First, },
  ]
  let ci = @judge.bradley_terry_ci(matches[:], n_boot=60, seed=7UL)
  assert_true(ci["A"].estimate > ci["B"].estimate)
  assert_true(ci["A"].lower <= ci["A"].upper)
  let elo = @judge.elo_ci(matches[:], n_boot=60, seed=7UL)
  assert_true(elo["A"].estimate > elo["C"].estimate)
  let lcwr = @judge.length_controlled_win_rate(
    [(1.0, 10.0), (0.0, -10.0), (1.0, 5.0), (0.0, -5.0)][:],
  )
  assert_true(lcwr >= 0.0 && lcwr <= 1.0)
  assert_true((@judge.geval_empirical([3.0, 5.0][:]) - 0.75).abs() < 1.0e-12)
  assert_eq(@judge.aggregate_votes([0.8, 0.6][:]), 0.7)
  assert_true(@judge.judge_cohen_kappa([1, 0, 1][:], [1, 0, 1][:]) > 0.99)
}
