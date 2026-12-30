// Position-swap debiased pairwise arena, Bradley-Terry MLE, bootstrap CIs and Elo leaderboard.

///|
/// Outcome of a single pairwise comparison.
#derive(Eq, @debug.Debug)
pub(all) enum Verdict {
  First
  Second
  Tie
}

///|
/// Debiased match record between two named contenders.
#derive(Eq, @debug.Debug)
pub(all) struct Match {
  a : String
  b : String
  verdict : Verdict
}

///|
/// Bradley-Terry estimate with paired bootstrap confidence interval.
#derive(Eq, @debug.Debug)
pub(all) struct RatingCi {
  estimate : Double
  lower : Double
  upper : Double
}

///|
/// Execute bidirectional position-swapped comparison `(a, b)` and `(b, a)`.
/// When the two orderings contradict each other, returns `Tie` to eliminate
/// position bias.
pub fn pairwise_arena(
  a : String,
  b : String,
  compare : (String, String) -> Verdict,
) -> Match {
  let fwd = compare(a, b)
  let rev = compare(b, a)
  let verdict = match (fwd, rev) {
    (First, Second) => First
    (Second, First) => Second
    _ => Tie
  }
  { a, b, verdict, }
}

///|
/// Asynchronous bidirectional position-swapped comparison for LLM judges.
pub async fn pairwise_arena_async(
  a : String,
  b : String,
  compare : async (String, String) -> Verdict,
) -> Match {
  let fwd = compare(a, b)
  let rev = compare(b, a)
  let verdict = match (fwd, rev) {
    (First, Second) => First
    (Second, First) => Second
    _ => Tie
  }
  { a, b, verdict, }
}

///|
/// Estimate latent strength scores via minorization-maximization Bradley-Terry MLE.
/// Ties contribute half a win to each player.
pub fn bradley_terry(
  matches : ArrayView[Match],
  iterations~ : Int32 = 80,
) -> Map[String, Double] {
  let ids : Array[String] = []
  let idx_of : Map[String, Int32] = Map([])
  for m in matches {
    if !idx_of.contains(m.a) {
      idx_of.set(m.a, ids.length())
      ids.push(m.a)
    }
    if !idx_of.contains(m.b) {
      idx_of.set(m.b, ids.length())
      ids.push(m.b)
    }
  }
  let n = ids.length()
  let out : Map[String, Double] = Map([])
  if n == 0 {
    return out
  }
  let wins = Array::make(n, 0.0)
  let games = Array::make(n * n, 0.0)
  for m in matches {
    let ia = idx_of.get(m.a).unwrap_or(0)
    let ib = idx_of.get(m.b).unwrap_or(0)
    if ia == ib {
      continue
    }
    games[ia * n + ib] = games[ia * n + ib] + 1.0
    games[ib * n + ia] = games[ib * n + ia] + 1.0
    match m.verdict {
      First => wins[ia] = wins[ia] + 1.0
      Second => wins[ib] = wins[ib] + 1.0
      Tie => {
        wins[ia] = wins[ia] + 0.5
        wins[ib] = wins[ib] + 0.5
      }
    }
  }
  let theta = Array::make(n, 1.0)
  for _iter = 0; _iter < iterations; _iter = _iter + 1 {
    let next = Array::make(n, 1.0)
    for i = 0; i < n; i = i + 1 {
      let mut denom = 0.0
      for j = 0; j < n; j = j + 1 {
        if i != j && games[i * n + j] > 0.0 {
          denom = denom + games[i * n + j] / (theta[i] + theta[j])
        }
      }
      if denom > 0.0 {
        let w = if wins[i] > 1.0e-6 { wins[i] } else { 1.0e-6 }
        next[i] = w / denom
      }
    }
    let mut geo = 0.0
    for i = 0; i < n; i = i + 1 {
      geo = geo + @math.ln(next[i])
    }
    let scale = @math.exp(geo / n.to_double())
    for i = 0; i < n; i = i + 1 {
      theta[i] = next[i] / scale
    }
  }
  for i = 0; i < n; i = i + 1 {
    out.set(ids[i], theta[i])
  }
  out
}

///|
fn next_u64(state : UInt64) -> UInt64 {
  let mut x = state
  x = x ^ (x << 13)
  x = x ^ (x >> 7)
  x = x ^ (x << 17)
  if x == 0UL {
    1UL
  } else {
    x
  }
}

///|
/// Compute Bradley-Terry estimates with deterministic bootstrap percentile confidence intervals.
pub fn bradley_terry_ci(
  matches : ArrayView[Match],
  level~ : Double = 0.95,
  n_boot~ : Int32 = 120,
  seed~ : UInt64 = 42UL,
  iterations~ : Int32 = 60,
) -> Map[String, RatingCi] {
  let base_fit = bradley_terry(matches, iterations~)
  let out : Map[String, RatingCi] = Map([])
  let m_len = matches.length()
  if m_len == 0 || n_boot <= 0 {
    for kv in base_fit {
      out.set(kv.0, { estimate: kv.1, lower: kv.1, upper: kv.1, })
    }
    return out
  }
  let samples : Map[String, Array[Double]] = Map([])
  for kv in base_fit {
    samples.set(kv.0, [])
  }
  let mut rng = if seed == 0UL { 1UL } else { seed }
  for _b = 0; _b < n_boot; _b = _b + 1 {
    let drawn : Array[Match] = []
    for _i = 0; _i < m_len; _i = _i + 1 {
      rng = next_u64(rng)
      let idx = (rng % m_len.to_uint64()).to_int()
      drawn.push(matches[idx])
    }
    let fit = bradley_terry(drawn[:], iterations~)
    for kv in base_fit {
      samples[kv.0].push(fit.get(kv.0).unwrap_or(kv.1))
    }
  }
  let tail = (1.0 - level) * 0.5
  for kv in base_fit {
    let xs = samples[kv.0]
    xs.sort()
    let lo_i = (tail * (xs.length() - 1).to_double()).to_int()
    let hi_i = ((1.0 - tail) * (xs.length() - 1).to_double()).to_int()
    let lo = xs[if lo_i < 0 { 0 } else { lo_i }]
    let hi = xs[if hi_i >= xs.length() { xs.length() - 1 } else { hi_i }]
    out.set(kv.0, { estimate: kv.1, lower: lo, upper: hi, })
  }
  out
}

///|
/// Convert Bradley-Terry strengths or direct match outcomes into an Elo rating
/// table centered around `base` (default `1000.0`).
pub fn elo_table(
  matches : ArrayView[Match],
  base~ : Double = 1000.0,
  k_factor~ : Double = 400.0,
) -> Map[String, Double] {
  let bt = bradley_terry(matches)
  let out : Map[String, Double] = Map([])
  for kv in bt {
    let rating = base + k_factor * @math.log10(kv.1)
    out.set(kv.0, rating)
  }
  out
}

///|
/// Convert Bradley-Terry bootstrap CIs into Elo ratings with 95% confidence bounds.
pub fn elo_ci(
  matches : ArrayView[Match],
  base~ : Double = 1000.0,
  k_factor~ : Double = 400.0,
  level~ : Double = 0.95,
  n_boot~ : Int32 = 120,
  seed~ : UInt64 = 42UL,
) -> Map[String, RatingCi] {
  let bt_ci = bradley_terry_ci(matches, level~, n_boot~, seed~)
  let out : Map[String, RatingCi] = Map([])
  for kv in bt_ci {
    let c = kv.1
    out.set(kv.0, {
      estimate: base + k_factor * @math.log10(c.estimate),
      lower: base + k_factor * @math.log10(c.lower),
      upper: base + k_factor * @math.log10(c.upper),
    })
  }
  out
}

///|
/// Estimate a length-controlled win rate in `[0.0, 1.0]` by adjusting each match outcome
/// against the average response length difference bias.
pub fn length_controlled_win_rate(
  outcomes : ArrayView[(Double, Double)],
) -> Double {
  let n = outcomes.length()
  if n == 0 {
    return 0.5
  }
  let mut sum_w = 0.0
  let mut sum_dl = 0.0
  for p in outcomes {
    sum_w = sum_w + p.0
    sum_dl = sum_dl + p.1
  }
  let mean_w = sum_w / n.to_double()
  let mean_dl = sum_dl / n.to_double()
  let mut num = 0.0
  let mut den = 0.0
  for p in outcomes {
    let dx = p.1 - mean_dl
    num = num + dx * (p.0 - mean_w)
    den = den + dx * dx
  }
  let beta = if den > 1.0e-12 { num / den } else { 0.0 }
  @spec.clamp_unit(mean_w - beta * mean_dl)
}
