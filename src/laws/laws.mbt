///|
/// Formally proved evaluation score clamping, pass-rate and dataset split invariants.
pub fn clamp_score_milli(
  score_milli : Int32,
) -> Int32 where {
  proof_ensure: r => 0 <= r && r <= 1000,
} {
  if score_milli < 0 {
    0
  } else if score_milli > 1000 {
    1000
  } else {
    score_milli
  }
}

///|
pub fn pass_rate_milli(
  passed : Int32,
  total : Int32,
) -> Int32 where {
  proof_require: 0 <= passed && passed <= total && total > 0,
  proof_ensure: r => 0 <= r && r <= 1000,
} {
  passed * 1000 / total
}

///|
pub fn sample_count_nonneg(
  a : Int32,
  b : Int32,
) -> Int32 where {
  proof_require: a >= 0 && b >= 0,
  proof_ensure: r => r >= 0,
} {
  a + b
}

///|
pub fn train_split_size(
  total : Int32,
  holdout : Int32,
) -> Int32 where {
  proof_require: 0 <= holdout && holdout <= total,
  proof_ensure: r => r >= 0 && r + holdout == total,
} {
  total - holdout
}

///|
pub fn delta_sign(
  cand_milli : Int32,
  base_milli : Int32,
) -> Int32 where {
  proof_ensure: r => r == -1 || r == 0 || r == 1,
} {
  if cand_milli > base_milli {
    1
  } else if cand_milli < base_milli {
    -1
  } else {
    0
  }
}
