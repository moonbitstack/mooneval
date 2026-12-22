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
  let norm = (raw - min_score) / span
  if norm < 0.0 {
    0.0
  } else if norm > 1.0 {
    1.0
  } else {
    norm
  }
}
