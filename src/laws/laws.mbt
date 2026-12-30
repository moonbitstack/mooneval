///|
/// Formally proved evaluation score clamping, pass-rate, arena symmetry and regression gate invariants.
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
/// Returns the pass rate in thousandths for `passed` out of `total`.
/// Requires `0 <= passed <= total` and `total > 0`.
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
/// Adds two non-negative sample counts.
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
/// Returns the training size after removing `holdout` from `total`.
/// Requires `0 <= holdout <= total`.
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
/// Sign of candidate minus baseline on a thousandth scale: -1, 0 or 1.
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

///|
/// Symmetric bidirectional verdict resolution: conflicting orderings map to tie (0).
pub fn swap_resolve(
  fwd : Int32,
  rev : Int32,
) -> Int32 where {
  proof_require: (fwd == -1 || fwd == 0 || fwd == 1) &&
  (rev == -1 || rev == 0 || rev == 1),
  proof_ensure: r => r == -1 || r == 0 || r == 1,
} {
  if fwd == 1 && rev == -1 {
    1
  } else if fwd == -1 && rev == 1 {
    -1
  } else {
    0
  }
}

///|
/// Swap-resolution anti-symmetry: reversing both inputs negates the resolved outcome.
pub fn swap_antisymmetric(
  fwd : Int32,
  rev : Int32,
) -> Int32 where {
  proof_require: (fwd == -1 || fwd == 0 || fwd == 1) &&
  (rev == -1 || rev == 0 || rev == 1),
  proof_ensure: r => r == 0,
} {
  let a = if fwd == 1 && rev == -1 {
    1
  } else if fwd == -1 && rev == 1 {
    -1
  } else {
    0
  }
  let b = if rev == 1 && fwd == -1 {
    1
  } else if rev == -1 && fwd == 1 {
    -1
  } else {
    0
  }
  a + b
}

///|
/// Efficiency penalty milli-score is always bounded in [0, 1000].
pub fn efficiency_milli(
  actual_steps : Int32,
  opt_steps : Int32,
) -> Int32 where {
  proof_require: actual_steps >= 0 && opt_steps > 0 && opt_steps <= 1000000,
  proof_ensure: r => 0 <= r && r <= 1000,
} {
  if actual_steps <= opt_steps {
    1000
  } else {
    opt_steps * 1000 / actual_steps
  }
}

///|
/// Weighted convex combination of two bounded milli-scores stays bounded in [0, 1000].
pub fn weighted_combo_milli(
  a : Int32,
  b : Int32,
  wa : Int32,
  wb : Int32,
) -> Int32 where {
  proof_require: 0 <= a &&
  a <= 1000 &&
  0 <= b &&
  b <= 1000 &&
  wa >= 0 &&
  wb >= 0 &&
  wa <= 1000 &&
  wb <= 1000 &&
  wa + wb > 0,
  proof_ensure: r => 0 <= r && r <= 1000,
} {
  (a * wa + b * wb) / (wa + wb)
}

///|
/// Minimum hard gate of two bounded milli-scores stays in [0, 1000] and never exceeds either input.
pub fn gate_min_milli(
  a : Int32,
  b : Int32,
) -> Int32 where {
  proof_require: 0 <= a && a <= 1000 && 0 <= b && b <= 1000,
  proof_ensure: r => 0 <= r && r <= a && r <= b && r <= 1000,
} {
  if a <= b {
    a
  } else {
    b
  }
}

///|
/// Noise sensitivity drop clamped to [0, 1000].
pub fn noise_drop_milli(
  clean_milli : Int32,
  noisy_milli : Int32,
) -> Int32 where {
  proof_require: 0 <= clean_milli &&
  clean_milli <= 1000 &&
  0 <= noisy_milli &&
  noisy_milli <= 1000,
  proof_ensure: r => 0 <= r && r <= 1000,
} {
  if clean_milli > noisy_milli {
    clean_milli - noisy_milli
  } else {
    0
  }
}

///|
/// Translation invariance of log-strength difference (Bradley-Terry shift invariance).
pub fn bt_shift_invariant(
  log_a : Int32,
  log_b : Int32,
  shift : Int32,
) -> Int32 where {
  proof_ensure: r => r == 0,
} {
  log_a + shift - (log_b + shift) - (log_a - log_b)
}

///|
/// Benjamini-Hochberg adjusted p-value clamping preserves `[0, 1000]` bounds and monotonicity.
pub fn fdr_clamp_milli(
  p_milli : Int32,
  prev_milli : Int32,
) -> Int32 where {
  proof_require: 0 <= p_milli &&
  p_milli <= 1000 &&
  0 <= prev_milli &&
  prev_milli <= 1000,
  proof_ensure: r => 0 <= r && r <= prev_milli && r <= 1000,
} {
  if p_milli < prev_milli {
    p_milli
  } else {
    prev_milli
  }
}

///|
/// Baseline non-inferiority gate: candidate passes iff `cand >= base - max_drop`.
pub fn baseline_margin_ok(
  cand_milli : Int32,
  base_milli : Int32,
  max_drop_milli : Int32,
) -> Bool where {
  proof_require: 0 <= cand_milli &&
  cand_milli <= 1000 &&
  0 <= base_milli &&
  base_milli <= 1000 &&
  0 <= max_drop_milli &&
  max_drop_milli <= 1000,
  proof_ensure: r => r == (cand_milli + max_drop_milli >= base_milli),
} {
  cand_milli >= base_milli - max_drop_milli
}
