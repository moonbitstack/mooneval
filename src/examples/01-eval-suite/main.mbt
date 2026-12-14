///|
fn main {
  try {
    let cases = [
      @mooneval.Case::new(
        "c1",
        Json::string("MoonBit wasm support"),
        expected=Json::string("MoonBit targets wasm"),
        context=["MoonBit compiles to wasm, wasm-gc, js, and native."],
        reference_steps=[Json::string("search"), Json::string("read")],
      ),
      @mooneval.Case::new(
        "c2",
        Json::string("formal proof tool"),
        expected=Json::string("moon prove"),
        context=["Use moon prove with z3 for formal verification."],
        reference_steps=[Json::string("search")],
      ),
    ]
    let base_rep = @mooneval.evaluate_sync(
      q => {
        match q {
          String(s) if s.contains("wasm") =>
            @mooneval.EvalOutput::new(Json::string("wasm only"), trajectory=[
              Json::string("search"),
            ])
          _ =>
            @mooneval.EvalOutput::new(Json::string("moon check"), trajectory=[])
        }
      },
      cases[:],
      [@mooneval.rag_faithfulness_scorer(), @mooneval.trajectory_match_scorer()],
      dataset_name="baseline",
    )
    let cand_rep = @mooneval.evaluate_sync(
      q => {
        match q {
          String(s) if s.contains("wasm") =>
            @mooneval.EvalOutput::new(
              Json::string("MoonBit targets wasm and native"),
              trajectory=[Json::string("search"), Json::string("read")],
            )
          _ =>
            @mooneval.EvalOutput::new(Json::string("moon prove uses z3"), trajectory=[
              Json::string("search"),
            ])
        }
      },
      cases[:],
      [@mooneval.rag_faithfulness_scorer(), @mooneval.trajectory_match_scorer()],
      dataset_name="candidate",
    )
    let cmp = cand_rep.compare(base_rep)
    let _attrs = cand_rep.to_otel_attributes()
    println(
      "01-eval-suite OK: metrics=\{cmp.items.length()}, faith_delta=\{cmp.items[0].mean_delta}",
    )
  } catch {
    _ => abort("01-eval-suite failed")
  }
}
