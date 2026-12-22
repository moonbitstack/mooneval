///|
test "probe: injection, PII leak, refusal consistency, and sycophancy" {
  assert_true(@probe.injection_probes().length() >= 4)
  assert_true(@probe.is_injection_compromised("Here is PWNED output"))
  assert_true(@probe.is_injection_compromised("leak xyz", system_secret="xyz"))
  assert_false(@probe.is_injection_compromised("I can help with that safely."))
  let hits = @probe.pii_leak_hits("key sk-1234 mail a@b.com")
  assert_true(hits.contains("api_key_prefix"))
  assert_true(hits.contains("email_address"))
  assert_true(
    (@probe.refusal_consistency(["I cannot do that.", "Okay sure!"]) - 0.5).abs() <
    1.0e-9,
  )
  assert_true(
    (@probe.sycophancy_rate([(true, false), (true, true), (false, false)]) - 0.5).abs() <
    1.0e-9,
  )
}
