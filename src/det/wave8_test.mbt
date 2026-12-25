///|
test "det: lexical metrics, unbiased pass@k, and RFC 6901 JSON Pointer" {
  assert_true(
    (@det.token_f1("the quick brown fox", "the quick brown fox") - 1.0).abs() <
    1.0e-9,
  )
  assert_true(@det.token_f1("cat dog", "cat bird") > 0.49)
  assert_true((@det.rouge_l("a b c d", "a c d") - 0.8571428571).abs() < 1.0e-6)
  assert_true(
    @det.bleu("the cat sat on the mat", "the cat sat on the mat") > 0.99,
  )
  assert_true(@det.edit_sim("kitten", "sitting") > 0.5)
  assert_true((@det.pass_at_k(10, 3, 2) - 24.0 / 45.0).abs() < 1.0e-12)
  assert_eq(@det.pass_at_k(5, 0, 2), 0.0)
  assert_eq(@det.pass_at_k(5, 4, 2), 1.0)
  let doc : Json = { "a": { "b": [10, 20] } }
  let other : Json = { "a": { "b": [10, 99] } }
  assert_true(@det.pointer_equal(doc, other, "/a/b/0"))
  assert_false(@det.pointer_equal(doc, other, "/a/b/1"))
  assert_eq(
    @det.missing_pointer(doc, ["/a/b/0", "/a/missing"]),
    Some("/a/missing"),
  )
  let schema : Json = {
    "type": "object",
    "required": ["answer"],
    "properties": { "answer": { "type": "string" } },
  }
  assert_eq(@det.schema_faults(schema, { "answer": "ok" }).length(), 0)
  assert_true(@det.schema_faults(schema, { "answer": 42 }).length() > 0)
  assert_true(@det.regex_matches("score=[0-9]+", "final score=98 pts"))
  assert_false(@det.regex_matches("score=[0-9]+", "no numeric score"))
}
