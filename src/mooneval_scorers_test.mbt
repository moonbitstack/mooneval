///|
fn assert_near(got : Double, want : Double, tol : Double) -> Unit {
  let diff = (got - want).abs()
  if diff > tol {
    abort("expected \{want}, got \{got} (diff=\{diff} > \{tol})")
  }
}

///|
test "exact and contains scorers cover pass, mismatch and missing expected" {
  let c = @mooneval.Case::new(
    "c1",
    Json::string("capital of France?"),
    expected=Json::string("Paris"),
  )
  let exact = @mooneval.exact_scorer()
  let hit = exact(c, @mooneval.EvalOutput::new(Json::string("Paris")))
  assert_true(hit.passed)
  assert_near(hit.value, 1.0, 1.0e-12)
  let miss = exact(c, @mooneval.EvalOutput::new(Json::string("Lyon")))
  assert_eq(miss.passed, false)
  assert_near(miss.value, 0.0, 1.0e-12)
  let empty = @mooneval.Case::new("c2", Json::string("capital?"))
  let none = exact(empty, @mooneval.EvalOutput::new(Json::string("Paris")))
  assert_eq(none.passed, false)
  assert_near(none.value, 0.0, 1.0e-12)
  let contains = @mooneval.contains_scorer()
  let sub = contains(
    c,
    @mooneval.EvalOutput::new(Json::string("The capital is Paris.")),
  )
  assert_true(sub.passed)
  assert_near(sub.value, 1.0, 1.0e-12)
  let named = @mooneval.contains_scorer(name="substring")
  let absent = named(
    c,
    @mooneval.EvalOutput::new(Json::string("The capital is Lyon.")),
  )
  assert_eq(absent.name, "substring")
  assert_eq(absent.passed, false)
  assert_near(absent.value, 0.0, 1.0e-12)
}

///|
test "json_field scorer reads one named field from structured objects" {
  let expected : Json = Json::object(
    Map([("answer", Json::string("42")), ("unit", Json::string("ms"))]),
  )
  let c = @mooneval.Case::new("f1", Json::string("q"), expected~)
  let out = @mooneval.EvalOutput::new(
    Json::object(
      Map([("answer", Json::string("42")), ("extra", Json::number(7.0))]),
    ),
  )
  let answer = @mooneval.json_field_scorer("answer")
  let ok = answer(c, out)
  assert_true(ok.passed)
  assert_near(ok.value, 1.0, 1.0e-12)
  let unit = @mooneval.json_field_scorer("unit")
  let bad = unit(c, out)
  assert_eq(bad.passed, false)
  assert_near(bad.value, 0.0, 1.0e-12)
  let missing = @mooneval.json_field_scorer("absent")
  let gone = missing(c, out)
  assert_eq(gone.passed, false)
  assert_eq(gone.name, "json_field")
}

///|
test "normalized and cosine similarity scorers honour their thresholds" {
  let norm = @moontest.scrub_dynamic()
  let c = @mooneval.Case::new(
    "n1",
    Json::string("q"),
    expected=Json::string("same"),
  )
  let normalized = @mooneval.normalized_scorer(norm)
  let ok = normalized(c, @mooneval.EvalOutput::new(Json::string("same")))
  assert_true(ok.passed)
  assert_near(ok.value, 1.0, 1.0e-12)
  let bad = normalized(c, @mooneval.EvalOutput::new(Json::string("different")))
  assert_eq(bad.passed, false)
  assert_near(bad.value, 0.0, 1.0e-12)

  let cos_case = @mooneval.Case::new(
    "cos1",
    Json::string("q"),
    expected=Json::string("alpha beta"),
  )
  let out = @mooneval.EvalOutput::new(Json::string("alpha gamma"))
  let cos = @mooneval.cosine_sim_scorer()
  let same = cos(
    cos_case,
    @mooneval.EvalOutput::new(Json::string("alpha beta")),
  )
  assert_near(same.value, 1.0, 1.0e-12)
  assert_true(same.passed)
  let loose = @mooneval.cosine_sim_scorer(threshold=0.49, name="cos_loose")
  let half = loose(cos_case, out)
  assert_near(half.value, 0.5, 1.0e-12)
  assert_true(half.passed)
  let strict = @mooneval.cosine_sim_scorer(threshold=0.6, name="cos_strict")
  let fail = strict(cos_case, out)
  assert_eq(fail.name, "cos_strict")
  assert_eq(fail.passed, false)
  let blank = @mooneval.EvalOutput::new(Json::string(""))
  let zero = cos(cos_case, blank)
  assert_near(zero.value, 0.0, 1.0e-12)
  assert_eq(zero.passed, false)
}

///|
test "trajectory match scorer supports ordered LCS and unordered F1" {
  let ref_steps : Array[Json] = [
    Json::string("a"),
    Json::string("b"),
    Json::string("c"),
  ]
  let c = @mooneval.Case::new(
    "t1",
    Json::string("q"),
    reference_steps=ref_steps,
  )
  let out = @mooneval.EvalOutput::new(Json::string("done"), trajectory=[
    Json::string("a"),
    Json::string("x"),
    Json::string("b"),
  ])
  let unordered = @mooneval.trajectory_match_scorer()
  let u = unordered(c, out)
  assert_near(u.value, 0.6666666666666666, 1.0e-12)
  assert_true(u.passed)
  let ordered = @mooneval.trajectory_match_scorer(ordered=true, threshold=0.6)
  let o = ordered(c, out)
  assert_near(o.value, 0.6666666666666666, 1.0e-12)
  assert_true(o.passed)

  let reversed_ref : Array[Json] = [Json::string("a"), Json::string("b")]
  let rev_case = @mooneval.Case::new(
    "t2",
    Json::string("q"),
    reference_steps=reversed_ref,
  )
  let rev_out = @mooneval.EvalOutput::new(Json::string("done"), trajectory=[
    Json::string("b"),
    Json::string("a"),
  ])
  let order_matters = @mooneval.trajectory_match_scorer(ordered=true)
  assert_near(order_matters(rev_case, rev_out).value, 0.5, 1.0e-12)
  assert_near(unordered(rev_case, rev_out).value, 1.0, 1.0e-12)

  let empty_case = @mooneval.Case::new("t3", Json::string("q"))
  let missing = unordered(empty_case, rev_out)
  assert_eq(missing.passed, false)
  assert_near(missing.value, 0.0, 1.0e-12)
  let empty_out = @mooneval.EvalOutput::new(Json::string("done"))
  let both_empty = unordered(
    @mooneval.Case::new("t4", Json::string("q"), reference_steps=[]),
    empty_out,
  )
  assert_true(both_empty.passed)
  assert_near(both_empty.value, 1.0, 1.0e-12)
}

///|
test "rag faithfulness and relevance scorers measure grounding and coverage" {
  let ctx = "The module compiles to wasm wasm-gc js and native targets."
  let c = @mooneval.Case::new(
    "r1",
    Json::string("module targets"),
    expected=Json::string("module targets"),
    context=[ctx],
  )
  let faith = @mooneval.rag_faithfulness_scorer()
  let partial = faith(
    c,
    @mooneval.EvalOutput::new(Json::string("module targets legacy")),
  )
  assert_near(partial.value, 0.6666666666666666, 1.0e-12)
  assert_true(partial.passed)
  let grounded = faith(
    c,
    @mooneval.EvalOutput::new(Json::string("module wasm native js targets")),
  )
  assert_near(grounded.value, 1.0, 1.0e-12)
  let strict = @mooneval.rag_faithfulness_scorer(threshold=0.7)
  let below = strict(
    c,
    @mooneval.EvalOutput::new(Json::string("module targets legacy")),
  )
  assert_eq(below.passed, false)

  let rel = @mooneval.rag_relevance_scorer()
  let full = rel(c, @mooneval.EvalOutput::new(Json::string("ignored")))
  assert_near(full.value, 1.0, 1.0e-12)
  assert_true(full.passed)
  let miss_case = @mooneval.Case::new(
    "r2",
    Json::string("missing words here"),
    context=[ctx],
  )
  let low = rel(miss_case, @mooneval.EvalOutput::new(Json::string("ignored")))
  assert_near(low.value, 0.0, 1.0e-12)
  assert_eq(low.passed, false)

  // Output context takes precedence over case context.
  let out_ctx_case = @mooneval.Case::new("r3", Json::string("wasm"))
  let out_ctx = @mooneval.EvalOutput::new(Json::string("ignored"), context=[
    "wasm wasm-gc js",
  ])
  let from_output = rel(out_ctx_case, out_ctx)
  assert_near(from_output.value, 1.0, 1.0e-12)
  let no_ctx = faith(
    @mooneval.Case::new("r4", Json::string("q")),
    @mooneval.EvalOutput::new(Json::string("anything")),
  )
  assert_eq(no_ctx.passed, false)
  assert_near(no_ctx.value, 0.0, 1.0e-12)
}
