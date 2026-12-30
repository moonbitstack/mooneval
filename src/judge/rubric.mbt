// Chain-of-thought rubric LLM-as-Judge backed by `@moonmuse.Provider` and `Cassette` replay.

///|
/// LLM-as-Judge scorer backed by `@moonmuse.Provider` with optional deterministic `@moontest/diff.Cassette` replay.
/// Requests chain-of-thought reasoning before the numeric score to reduce anchoring bias.
pub fn llm_judge_scorer(
  provider : &@moonmuse.Provider,
  model~ : String = "gpt-4o-mini",
  rubric~ : String = "Score 0.0 to 1.0 for correctness.",
  threshold~ : Double = 0.7,
  cassette? : @moontest_diff.Cassette,
  name~ : String = "llm_judge",
) -> @spec.AsyncScorer {
  async fn(c, out) {
    let key = "\{name}:\{c.id}:\{@moonjson.dumps(out.output)}"
    let cached = match cassette {
      Some(cas) => cas.lookup(key)
      None => None
    }
    let reply_text = match cached {
      Some(String(s)) => s
      Some(other) => @moonjson.dumps(other)
      None => {
        let prompt = "Rubric: \{rubric}\nInput: \{@moonjson.dumps(c.input)}\nOutput: \{@moonjson.dumps(out.output)}\nThink step by step, then reply with JSON {\"reason\": \"...\", \"score\": <0..1>}."
        let req = @moonmuse.Request::new(
          model,
          [@moonmuse.Message::user(prompt)],
          temperature=0.0,
        )
        let rep = provider.chat(req) catch {
          _ => raise @spec.ProviderErr("llm_judge provider call failed")
        }
        let txt = rep.text()
        match cassette {
          Some(cas) => cas.record(key, Json::string(txt))
          None => ()
        }
        txt
      }
    }
    let parsed = @moonjson.loads(reply_text, flavor=@moonjson.strict) catch {
      _ => Json::object(Map([("score", Json::number(0.0))]))
    }
    let (val, reason_opt) = match parsed {
      Object(m) => {
        let s = match m.get("score") {
          Some(Number(n, ..)) => n
          _ => 0.0
        }
        let r = match m.get("reason") {
          Some(String(t)) => Some(t)
          _ => None
        }
        (s, r)
      }
      Number(n, ..) => (n, None)
      _ => (0.0, None)
    }
    let bounded = @spec.clamp_unit(val)
    let ok = bounded >= threshold
    {
      name,
      value: bounded,
      passed: ok,
      reason: if ok {
        None
      } else {
        Some(reason_opt.unwrap_or("judge score < threshold"))
      },
    }
  }
}

///|
/// Aggregate multiple judge vote scores into a single mean score in `[0.0, 1.0]`.
pub fn aggregate_votes(votes : ArrayView[Double]) -> Double {
  if votes.length() == 0 {
    return 0.0
  }
  let mut sum = 0.0
  for v in votes {
    sum = sum + @spec.clamp_unit(v)
  }
  sum / votes.length().to_double()
}

///|
/// Inter-rater agreement Cohen's kappa delegated to `@moonstat/metrics.cohen_kappa`.
pub fn judge_cohen_kappa(
  rater_a : ArrayView[Int32],
  rater_b : ArrayView[Int32],
) -> Double raise @stat_spec.Refused {
  @stat_metrics.cohen_kappa(rater_a, rater_b)
}
