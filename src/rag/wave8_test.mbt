///|
test "rag: atomic claim hallucination, citation precision, and noise sensitivity" {
  let ctx = ["MoonBit compiles to wasm and native targets."]
  let (rate, bad) = @rag.hallucination(
    "MoonBit compiles to wasm. Mars orbit takes 9999 years.", ctx,
  )
  assert_true((rate - 0.5).abs() < 1.0e-9)
  assert_eq(bad.length(), 1)
  assert_true((@rag.citation_precision([0, 2], 1) - 0.5).abs() < 1.0e-9)
  assert_true((@rag.noise_sensitivity(0.9, 0.65) - 0.25).abs() < 1.0e-9)
  assert_eq(@rag.noise_sensitivity(0.5, 0.8), 0.0)
}
