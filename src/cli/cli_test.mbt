///|
test "cli_spec configures binary name and dataset option" {
  let help = @cli.cli_spec(bin_name="mev").help()
  assert_true(help.contains("mev"))
  assert_true(help.contains("dataset"))
}

///|
test "run_cli handles empty args, help, version and dataset evaluation" {
  assert_true(@cli.run_cli([], bin_name="mooneval").contains("mooneval"))
  assert_true(@cli.run_cli(["--help"], bin_name="meval").contains("meval"))
  assert_eq(@cli.run_cli(["--version"], bin_name="mev"), "0.1.1")
  let out = @cli.run_cli(["--dataset", "smoke"], bin_name="meval")
  assert_true(out.contains("\"smoke\""))
  assert_true(out.contains("\"exact\""))
}
