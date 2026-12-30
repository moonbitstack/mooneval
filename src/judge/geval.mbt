// Probability-weighted G-Eval expected score eliminating discrete integer clumping.

///|
/// Compute the softmax-normalized expectation over `(score_value, logprob)` pairs,
/// then normalize to `[0.0, 1.0]` given `[min_score, max_score]`.
pub fn geval_expected(
  score_logprobs : ArrayView[(Double, Double)],
  min_score~ : Double = 1.0,
  max_score~ : Double = 5.0,
) -> Double {
  if score_logprobs.length() == 0 {
    return 0.0
  }
  let mut max_lp = score_logprobs[0].1
  for pair in score_logprobs {
    if pair.1 > max_lp {
      max_lp = pair.1
    }
  }
  let mut w_sum = 0.0
  let mut s_sum = 0.0
  for pair in score_logprobs {
    let w = @math.exp(pair.1 - max_lp)
    w_sum = w_sum + w
    s_sum = s_sum + w * pair.0
  }
  if w_sum == 0.0 {
    return 0.0
  }
  let raw = s_sum / w_sum
  let span = max_score - min_score
  if span <= 0.0 {
    return 0.0
  }
  @spec.clamp_unit((raw - min_score) / span)
}

///|
/// Compute a temperature-scaled empirical G-Eval score over discrete rating counts
/// (e.g. from sampled judge completions) normalized to `[0.0, 1.0]`.
pub fn geval_empirical(
  ratings : ArrayView[Double],
  min_score~ : Double = 1.0,
  max_score~ : Double = 5.0,
) -> Double {
  if ratings.length() == 0 {
    return 0.0
  }
  let span = max_score - min_score
  if span <= 0.0 {
    return 0.0
  }
  let mut sum = 0.0
  for r in ratings {
    sum = sum + r
  }
  @spec.clamp_unit((sum / ratings.length().to_double() - min_score) / span)
}

///|
/// Build an `@spec.Scorer` wrapping `geval_expected` over a caller-supplied logprob extractor.
pub fn geval_scorer(
  extractor : (@spec.Case, @spec.EvalOutput) -> Array[(Double, Double)],
  min_score~ : Double = 1.0,
  max_score~ : Double = 5.0,
  threshold~ : Double = 0.6,
  name~ : String = "geval",
) -> @spec.Scorer {
  (c, out) => {
    let val = geval_expected(extractor(c, out)[:], min_score~, max_score~)
    let ok = val >= threshold
    {
      name,
      value: val,
      passed: ok,
      reason: if ok {
        None
      } else {
        Some("geval score < threshold")
      },
    }
  }
}
