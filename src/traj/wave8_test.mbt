///|
test "traj: graph transition compliance, failed step locator, and efficiency" {
  let edges = [("start", "search"), ("search", "answer")]
  assert_eq(@traj.check_transitions(["start", "search", "answer"], edges), None)
  assert_eq(@traj.check_transitions(["start", "answer"], edges), Some(1))
  assert_eq(@traj.failed_step(["a", "b", "c"], ["a", "x", "c"]), Some(1))
  assert_eq(@traj.failed_step(["a", "b"], ["a", "b"]), None)
  assert_eq(@traj.step_efficiency(2, 2), 1.0)
  assert_true((@traj.step_efficiency(5, 2) - 0.4).abs() < 1.0e-9)
}
