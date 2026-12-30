///|
test "cli help, version, formats and baseline exit codes" {
  assert_true(@cli.cli_spec().help().contains("--dataset"))
  assert_true(@cli.run_cli(["--help"][:]).contains("mooneval"))
  assert_true(@cli.run_cli(["--version"][:]).contains("0.2.2"))
  let (rc_md, md) = @cli.run_cli_status(["--format", "markdown"][:])
  assert_eq(rc_md, 0)
  assert_true(md.contains("| :--: |"))
  let (rc_nd, nd) = @cli.run_cli_status(["--format", "ndjson"][:])
  assert_eq(rc_nd, 0)
  assert_true(nd.contains("\"case_id\""))
  let (rc_ok, _) = @cli.run_cli_status(["--baseline", "0.9"][:])
  assert_eq(rc_ok, 0)
  let (rc_bad, _) = @cli.run_cli_status(["--baseline", "1.1"][:])
  assert_eq(rc_bad, 1)
}
