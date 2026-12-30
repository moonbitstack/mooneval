///|
/// Builds the `mooneval`/`meval`/`mev` command specification with `--dataset`,
/// `--format`, `--baseline` and `--cassette` options.
pub fn cli_spec(bin_name~ : String = "mooneval") -> @mooncli.Spec {
  @mooncli.Spec::of(
    bin_name,
    version="0.2.2",
    about="Offline AI agent and LLM evaluation CLI",
    options=[
      @mooncli.OptSpec::of(
        "dataset",
        short='d',
        long="dataset",
        about="Dataset name for evaluation output",
        default_val="demo",
      ),
      @mooncli.OptSpec::of(
        "format",
        short='f',
        long="format",
        about="Output format: json, ndjson, csv or markdown",
        default_val="json",
      ),
      @mooncli.OptSpec::of(
        "baseline",
        short='b',
        long="baseline",
        about="Optional baseline threshold in [0.0, 1.0]",
        default_val="",
      ),
      @mooncli.OptSpec::of(
        "cassette",
        short='c',
        long="cassette",
        about="Optional deterministic cassette label",
        default_val="",
      ),
    ],
  )
}

///|
/// Parses `argv` against `cli_spec(bin_name~)` and returns `(exit_code, output)`.
/// Empty `argv` prints help with exit code `0`.
pub fn run_cli_status(
  argv : ArrayView[String],
  bin_name~ : String = "mooneval",
) -> (Int32, String) {
  let spec = cli_spec(bin_name~)
  if argv.length() == 0 {
    return (0, spec.help())
  }
  match (spec.parse(argv) catch { err => return (2, "error: \{err}") }) {
    @mooncli.Help(h) => (0, h)
    @mooncli.Version(v) => (0, v)
    @mooncli.Complete(cands) => (0, cands.map(c => c.value).join("\n"))
    @mooncli.Run(res) => {
      let ds = res.get_string("dataset").unwrap_or("demo")
      let fmt = res.get_string("format").unwrap_or("json")
      let base_s = res.get_string("baseline").unwrap_or("")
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
        err => return (1, "eval failed: \{err}")
      }
      let code : Int32 = if base_s.length() > 0 {
        let min_score = @moonjson.loads(base_s, flavor=@moonjson.strict) catch {
          _ => Json::number(1.0)
        }
        let thresh = match min_score {
          Number(n, ..) => n
          _ => 1.0
        }
        if rep.summaries.length() > 0 && rep.summaries[0].mean < thresh {
          1
        } else {
          0
        }
      } else {
        0
      }
      let body = match fmt {
        "ndjson" => rep.to_ndjson()
        "csv" => rep.to_csv() catch { err => return (1, "csv failed: \{err}") }
        "markdown" => rep.to_markdown()
        _ => @moonjson.dumps(@json.ToJson::to_json(rep))
      }
      (code, body)
    }
  }
}

///|
/// Parses `argv` against `cli_spec(bin_name~)` and returns the help text,
/// version string, formatted evaluation report, or error message.
pub fn run_cli(
  argv : ArrayView[String],
  bin_name~ : String = "mooneval",
) -> String {
  run_cli_status(argv, bin_name~).1
}
