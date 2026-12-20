///|
/// Builds the `mooneval`/`meval`/`mev` command specification with the
/// `--dataset` option.
pub fn cli_spec(bin_name~ : String = "mooneval") -> @mooncli.Spec {
  @mooncli.Spec::of(
    bin_name,
    version="0.1.2",
    about="Offline AI agent and LLM evaluation CLI",
    options=[
      @mooncli.OptSpec::of(
        "dataset",
        short='d',
        long="dataset",
        about="Dataset name for evaluation output",
        default_val="demo",
      ),
    ],
  )
}

///|
/// Parses `argv` against `cli_spec(bin_name~)` and returns the help text,
/// version string, serialized JSON evaluation report, or error message.
/// Empty `argv` prints help instead of running implicitly.
pub fn run_cli(
  argv : ArrayView[String],
  bin_name~ : String = "mooneval",
) -> String {
  let spec = cli_spec(bin_name~)
  if argv.length() == 0 {
    return spec.help()
  }
  match (spec.parse(argv) catch { err => return "error: \{err}" }) {
    @mooncli.Help(h) => h
    @mooncli.Version(v) => v
    @mooncli.Run(res) => {
      let ds = res.get_string("dataset").unwrap_or("demo")
      let c = @mooneval.Case::new(
        "1",
        Json::string("2+2"),
        expected=Json::string("4"),
      )
      let rep = @mooneval.evaluate_sync(
        _ => @mooneval.EvalOutput::new(Json::string("4")),
        [c][:],
        [@mooneval.exact_scorer()],
        dataset_name=ds,
      ) catch {
        err => return "eval failed: \{err}"
      }
      @moonjson.dumps(@json.ToJson::to_json(rep))
    }
  }
}
