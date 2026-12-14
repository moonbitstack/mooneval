///|
fn main {
  let spec = @mooncli.Spec::of(
    "mooneval",
    version="0.0.1",
    about="Offline AI agent and LLM evaluation CLI",
    options=[
      @mooncli.OptSpec::of(
        "dataset",
        short='d',
        long="dataset",
        default_val="demo",
      ),
    ],
  )
  match
    (spec.parse(["--dataset", "demo"][:]) catch { _ => abort("cli failed") }) {
    @mooncli.Help(h) => println(h)
    @mooncli.Version(v) => println(v)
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
        _ => abort("eval failed")
      }
      println(@json.ToJson::to_json(rep).stringify())
    }
  }
}
