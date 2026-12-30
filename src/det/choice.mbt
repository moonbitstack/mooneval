// Log-likelihood multiple-choice benchmarks, perplexity and probability calibration.

///|
/// Multiple-choice accuracy from raw choice log-likelihoods (`acc`).
pub fn loglikelihood_acc(
  choice_logprobs : ArrayView[Double],
  gold_index : Int32,
) -> Double {
  let n = choice_logprobs.length()
  if n == 0 || gold_index < 0 || gold_index >= n {
    return 0.0
  }
  let mut best_i = 0
  let mut best_lp = choice_logprobs[0]
  for i = 1; i < n; i = i + 1 {
    if choice_logprobs[i] > best_lp {
      best_lp = choice_logprobs[i]
      best_i = i
    }
  }
  if best_i == gold_index {
    1.0
  } else {
    0.0
  }
}

///|
/// Length-normalized multiple-choice accuracy (`acc_norm`) dividing each choice
/// log-likelihood by its byte or character length to remove length bias.
pub fn acc_norm(
  choice_logprobs : ArrayView[Double],
  choice_lengths : ArrayView[Int32],
  gold_index : Int32,
) -> Double {
  let n = choice_logprobs.length()
  if n == 0 || choice_lengths.length() != n || gold_index < 0 || gold_index >= n {
    return 0.0
  }
  let mut best_i = 0
  let mut best_score = choice_logprobs[0] /
    (if choice_lengths[0] > 0 { choice_lengths[0].to_double() } else { 1.0 })
  for i = 1; i < n; i = i + 1 {
    let denom = if choice_lengths[i] > 0 {
      choice_lengths[i].to_double()
    } else {
      1.0
    }
    let s = choice_logprobs[i] / denom
    if s > best_score {
      best_score = s
      best_i = i
    }
  }
  if best_i == gold_index {
    1.0
  } else {
    0.0
  }
}

///|
/// Token-level perplexity `exp(-mean(logprobs))`.
pub fn perplexity(token_logprobs : ArrayView[Double]) -> Double {
  if token_logprobs.length() == 0 {
    return 1.0
  }
  let mut sum = 0.0
  for lp in token_logprobs {
    sum = sum + lp
  }
  @math.exp(-sum / token_logprobs.length().to_double())
}

///|
/// Bits per byte `(-sum(logprobs) / total_bytes) / ln(2)`.
pub fn bits_per_byte(
  token_logprobs : ArrayView[Double],
  total_bytes : Int32,
) -> Double {
  if token_logprobs.length() == 0 || total_bytes <= 0 {
    return 0.0
  }
  let mut sum = 0.0
  for lp in token_logprobs {
    sum = sum + lp
  }
  -sum / (total_bytes.to_double() * @math.ln(2.0))
}

///|
/// Expected Calibration Error delegated to `@moonstat/metrics.ece`.
pub fn ece_metric(
  labels : ArrayView[Int32],
  probs : ArrayView[Double],
  n_bins~ : Int32 = 10,
) -> Double raise @stat_spec.Refused {
  @stat_metrics.ece(labels, probs, n_bins~)
}

///|
/// Brier score delegated to `@moonstat/metrics.brier_score`.
pub fn brier_metric(
  labels : ArrayView[Int32],
  probs : ArrayView[Double],
) -> Double raise @stat_spec.Refused {
  @stat_metrics.brier_score(labels, probs)
}
