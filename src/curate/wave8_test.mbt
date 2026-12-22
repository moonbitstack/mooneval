///|
test "curate: uniqueness, hardness, mistakenness, near_dups, and coreset" {
  let emb = [[0.0, 0.0], [0.01, 0.0], [10.0, 0.0]]
  let uniq = @curate.uniqueness(emb)
  assert_true(uniq[2] > 0.99)
  assert_true(uniq[0] < 0.01)
  assert_true(@curate.hardness([0.5, 0.5]) > 0.99)
  assert_true(@curate.hardness([1.0, 0.0]) < 1.0e-9)
  assert_true((@curate.mistakenness([0.9, 0.1], 1) - 0.8).abs() < 1.0e-9)
  assert_eq(@curate.mistakenness([0.9, 0.1], 0), 0.0)
  assert_eq(@curate.near_dups(emb, 0.05), [(0, 1)])
  let core = @curate.select_coreset(emb, 2)
  assert_eq(core, [0, 2])
}
