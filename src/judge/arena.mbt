// Position-swap debiased pairwise arena, Bradley-Terry MLE, and Elo leaderboard.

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
