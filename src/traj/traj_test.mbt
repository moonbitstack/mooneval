///|
test "five-mode trajectory matching matrix" {
  let ref_s : Array[Json] = [Json::string("a"), Json::string("b")]
  let rev_s : Array[Json] = [Json::string("b"), Json::string("a")]
  let extra_s : Array[Json] = [
    Json::string("a"),
    Json::string("x"),
    Json::string("b"),
  ]
  assert_eq(@traj.match_trajectory(ref_s[:], ref_s[:], mode=@traj.Strict), 1.0)
  assert_eq(@traj.match_trajectory(rev_s[:], ref_s[:], mode=@traj.Strict), 0.0)
  assert_eq(
    @traj.match_trajectory(rev_s[:], ref_s[:], mode=@traj.Unordered),
    1.0,
  )
  assert_true(
    @traj.match_trajectory(rev_s[:], ref_s[:], mode=@traj.Ordered) < 1.0,
  )
  assert_eq(
    @traj.match_trajectory([Json::string("a")][:], ref_s[:], mode=@traj.Subset),
    1.0,
  )
  assert_eq(
    @traj.match_trajectory(extra_s[:], ref_s[:], mode=@traj.Superset),
    1.0,
  )
}

///|
test "AST canonical equality ignores object key order and StateDiffMetric scores outcome" {
  let a : Json = Json::object(
    Map([("b", Json::number(2.0)), ("a", Json::number(1.0))]),
  )
  let b : Json = Json::object(
    Map([("a", Json::number(1.0)), ("b", Json::number(2.0))]),
  )
  assert_true(@traj.tool_ast_equal(a, b))
  let m = @traj.StateDiffMetric::new()
  let c = @spec.Case::new("s1", Json::string("task"), expected=a)
  let out = @spec.EvalOutput::new(b, trajectory=[Json::string("alt_path")])
  let es = @spec.Metric::score(m, c, out)
  assert_true(es.score.passed)
  assert_eq(es.score.value, 1.0)
}
