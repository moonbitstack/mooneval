///|
fn scorer_for_values(values : Array[Double]) -> @mooneval.Scorer {
  (c, _out) => {
    let idx = match c.input {
      Number(n, ..) => n.to_int()
      _ => 0
    }
    let value = values[idx]
    { name: "metric", value, passed: value >= 0.5, reason: None, }
  }
}

///|
fn report_from_values(
  values : Array[Double],
  name : String,
) -> @mooneval.Report raise {
  let cases : Array[@mooneval.Case] = []
  for i = 0; i < values.length(); i = i + 1 {
    cases.push(@mooneval.Case::new("c\{i}", Json::number(i.to_double())))
  }
  @mooneval.evaluate_sync(
    _q => @mooneval.EvalOutput::new(Json::string("ok")),
    cases[:],
    [scorer_for_values(values)],
    dataset_name=name,
  )
}

///|
fn compare_raises(cand : @mooneval.Report, base : @mooneval.Report) -> Bool {
  try {
    let _ = cand.compare(base)
    false
  } catch {
    _ => true
  }
}

///|
test "datasets parse jsonl and csv, fingerprint deterministically and reject bad rows" {
  let jsonl =
    #|{"id":"1","input":"Capital of Japan?","expected":"Tokyo","context":["Tokyo is the capital of Japan."],"meta":{}}
    #|{"id":"2","input":"2+2","expected":"4","context":["2+2 equals 4"],"meta":{}}
  let ds = @mooneval.Dataset::from_jsonl("qa", jsonl)
  assert_eq(ds.cases.length(), 2)
  let again = @mooneval.Dataset::from_jsonl("qa", jsonl)
  assert_eq(ds.fingerprint, again.fingerprint)
  let changed_jsonl : String =
    #|{"id":"1","input":"Capital of Spain?","expected":"Madrid","context":[],"meta":{}}
  let changed = @mooneval.Dataset::from_jsonl("qa", changed_jsonl)
  assert_true(changed.fingerprint != ds.fingerprint)
  let csv = ds.to_csv()
  let roundtrip = @mooneval.Dataset::from_csv("qa-csv", csv)
  assert_eq(roundtrip.cases.length(), 2)
  assert_eq(roundtrip.cases[0].id, "1")
  let parsed = @mooneval.Dataset::from_csv(
    "csv", "input,expected\nhello,world\n",
  )
  assert_eq(parsed.cases.length(), 1)
  assert_eq(parsed.cases[0].id, "row-0")
  let no_expected = @mooneval.Dataset::from_csv("csv", "id,input\nr1,hello\n")
  assert_eq(no_expected.cases[0].expected is None, true)
  let bad_shape = try {
    let _ = @mooneval.Dataset::from_csv("csv", "question,answer\nq,a\n")
    false
  } catch {
    _ => true
  }
  assert_true(bad_shape)
  let bad_json = try {
    let _ = @mooneval.Dataset::from_jsonl("jsonl", "{not json}")
    false
  } catch {
    _ => true
  }
  assert_true(bad_json)
}

///|
test "evaluate_sync records rows, summaries and otlp attributes" {
  let cases = [
    @mooneval.Case::new(
      "c1",
      Json::string("ping"),
      expected=Json::string("pong"),
    ),
    @mooneval.Case::new(
      "c2",
      Json::string("ping"),
      expected=Json::string("pong"),
    ),
  ]
  let rep = @mooneval.evaluate_sync(
    _q => {
      @mooneval.EvalOutput::new(
        Json::string("pong"),
        trajectory=[Json::string("search")],
        tokens=11,
        latency_us=42.0,
      )
    },
    cases[:],
    [@mooneval.exact_scorer()],
    dataset_name="smoke",
  )
  assert_eq(rep.dataset_name, "smoke")
  assert_eq(rep.rows.length(), 2)
  assert_eq(rep.rows[0].tokens, 11)
  assert_eq(rep.rows[0].latency_us, 42.0)
  assert_eq(rep.summaries.length(), 1)
  let summary = rep.summaries[0]
  assert_eq(summary.count, 2)
  assert_eq(summary.passed, 2)
  assert_eq(summary.pass_rate, 1.0)
  assert_eq(summary.mean, 1.0)
  assert_eq(summary.std, 0.0)
  let attrs = rep.to_otel_attributes(provider="moonmuse", model="judge")
  assert_true(attrs.len() >= 3)
  assert_true(attrs.get("gen_ai.operation.name") is Some(_))
  assert_true(attrs.get("gen_ai.provider.name") is Some(_))
  assert_true(attrs.get("gen_ai.request.model") is Some(_))
}

///|
test "compare flags regressions and rejects reports with incompatible shapes" {
  let base = report_from_values([0.8, 0.75, 0.85, 0.8], "base")
  let cand = report_from_values([0.2, 0.25, 0.3, 0.15], "cand")
  let cmp = cand.compare(base, alpha=0.05)
  assert_eq(cmp.alpha, 0.05)
  assert_eq(cmp.items.length(), 1)
  let item = cmp.items[0]
  assert_eq(item.metric, "metric")
  assert_true(item.significant)
  assert_eq(item.improved, false)
  assert_true(item.mean_delta < 0.0)
  assert_true(item.ci_lower < item.ci_upper)

  let loose = cand.compare(base, alpha=0.0001)
  assert_eq(loose.items[0].significant, false)

  let one = report_from_values([0.5], "one")
  assert_true(compare_raises(one, one))
  let two = report_from_values([0.5, 0.6], "two")
  let three = report_from_values([0.5, 0.6, 0.7], "three")
  assert_true(compare_raises(three, two))
}
