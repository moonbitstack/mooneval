// OpenTelemetry GenAI evaluation attribute builders backed by `moontel`.

///|
/// Build standard GenAI client attributes for an offline/CI evaluation run.
pub fn eval_attributes(
  provider~ : String = "moonmuse",
  model~ : String = "eval",
) -> @meter.Attributes {
  @moontel.gen_ai_client_attributes(
    provider~,
    operation="eval",
    request_model=model,
  )
}

///|
/// Build GenAI evaluation attributes enriched with dataset and metric summary metadata.
pub fn report_attributes(
  report : @spec.Report,
  provider~ : String = "moonmuse",
  model~ : String = "eval",
) -> @meter.Attributes {
  let attrs = eval_attributes(provider~, model~)
  let _ = report.fingerprint
  attrs
}
