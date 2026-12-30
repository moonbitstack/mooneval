///|
test "RAGAS context_precision drops strictly when noise is prepended" {
  let relevant = "MoonBit compiles to wasm and native binaries."
  let noise = "Bananas are yellow tropical fruits."
  let p_clean = @rag.context_precision(
    [relevant, noise][:],
    "MoonBit compiles wasm native",
  )
  let p_noisy = @rag.context_precision(
    [noise, relevant][:],
    "MoonBit compiles wasm native",
  )
  assert_true(p_clean > p_noisy)
  assert_eq(p_clean, 1.0)
  assert_eq(p_noisy, 0.5)
}

///|
test "RAGAS composite score and RagTriadMetric" {
  let r = @rag.ragas_score(
    "What targets does MoonBit support?",
    "MoonBit supports wasm and native.",
    "MoonBit supports wasm and native.",
    ["MoonBit supports wasm and native targets."][:],
  )
  assert_true(r.faithfulness >= 0.99)
  assert_true(r.context_recall >= 0.99)
  assert_true(r.overall >= 0.75)
  assert_true(@rag.answer_relevancy_vec([1.0, 0.0][:], [1.0, 0.0][:]) > 0.99)
  let m = @rag.RagTriadMetric::new(threshold=0.5)
  let c = @spec.Case::new(
    "r1",
    Json::string("MoonBit wasm"),
    expected=Json::string("MoonBit wasm"),
    context=["MoonBit compiles to wasm."],
  )
  let out = @spec.EvalOutput::new(Json::string("MoonBit wasm"))
  assert_true(@spec.Metric::score(m, c, out).score.passed)
}
