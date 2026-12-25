// Data-centric vision/multimodal sample curation metrics: uniqueness, hardness,
// mistakenness (likely mislabeled samples), and near-duplicate clustering.

///|
fn l2_dist(a : ArrayView[Double], b : ArrayView[Double]) -> Double {
  let m = if a.length() < b.length() { a.length() } else { b.length() }
  let mut s = 0.0
  for i = 0; i < m; i = i + 1 {
    let d = a[i] - b[i]
    s = s + d * d
  }
  s.sqrt()
}

///|
/// Normalized nearest-neighbor distance uniqueness score in `[0.0, 1.0]` for
/// each sample embedding, backed by `moonvec/index.Flat`.
pub fn uniqueness(embeddings : ArrayView[Array[Double]]) -> Array[Double] {
  let n = embeddings.length()
  if n == 0 {
    return []
  }
  if n == 1 {
    return [1.0]
  }
  let idx = @index.Flat::new(metric=@index.L2)
  for emb in embeddings {
    let _ = idx.add(emb)
  }
  let nn = Array::make(n, 0.0)
  let mut max_d = 0.0
  for i = 0; i < n; i = i + 1 {
    let hits = idx.search(embeddings[i][:], 2)
    let mut best = 0.0
    for h in hits {
      if h.0 != i {
        best = h.1
        break
      }
    }
    nn[i] = best
    if best > max_d {
      max_d = best
    }
  }
  if max_d <= 0.0 {
    return Array::make(n, 0.0)
  }
  nn.map(d => d / max_d)
}

///|
/// Normalized Shannon entropy hardness score in `[0.0, 1.0]` from predicted
/// class probability vectors.
pub fn hardness(probs : ArrayView[Double]) -> Double {
  let k = probs.length()
  if k <= 1 {
    return 0.0
  }
  let mut ent = 0.0
  for p in probs {
    if p > 1.0e-12 {
      ent = ent - p * @math.ln(p)
    }
  }
  let max_ent = @math.ln(k.to_double())
  if max_ent <= 0.0 {
    0.0
  } else {
    let h = ent / max_ent
    if h < 0.0 {
      0.0
    } else if h > 1.0 {
      1.0
    } else {
      h
    }
  }
}

///|
/// Estimate label mistakenness `p(top_pred) - p(given_label)` clamped to
/// `[0.0, 1.0]` (higher implies stronger suspicion of a mislabeled sample).
pub fn mistakenness(probs : ArrayView[Double], given_label : Int32) -> Double {
  if probs.length() == 0 || given_label < 0 || given_label >= probs.length() {
    return 0.0
  }
  let mut max_p = probs[0]
  for p in probs {
    if p > max_p {
      max_p = p
    }
  }
  let diff = max_p - probs[given_label]
  if diff < 0.0 {
    0.0
  } else if diff > 1.0 {
    1.0
  } else {
    diff
  }
}

///|
/// Identify pairs of sample indices whose embedding L2 distance is at most `eps`.
pub fn near_dups(
  embeddings : ArrayView[Array[Double]],
  eps : Double,
) -> Array[(Int32, Int32)] {
  let out : Array[(Int32, Int32)] = []
  let n = embeddings.length()
  for i = 0; i < n; i = i + 1 {
    for j = i + 1; j < n; j = j + 1 {
      if l2_dist(embeddings[i], embeddings[j]) <= eps {
        out.push((i, j))
      }
    }
  }
  out
}

///|
/// Identify near-duplicate embedding pairs within L2 radius `eps` using
/// `moonvec/index.Hnsw` approximate nearest-neighbor retrieval.
pub fn hnsw_near_dups(
  embeddings : ArrayView[Array[Double]],
  eps : Double,
  k~ : Int32 = 8,
) -> Array[(Int32, Int32)] {
  let n = embeddings.length()
  if n < 2 {
    return []
  }
  let idx = @index.Hnsw::new(metric=@index.L2)
  for emb in embeddings {
    let _ = idx.add(emb)
  }
  let kk = if k < 2 { 2 } else if k > n { n } else { k }
  let seen : Map[String, Bool] = Map([])
  let out : Array[(Int32, Int32)] = []
  for i = 0; i < n; i = i + 1 {
    let hits = idx.search(embeddings[i][:], kk)
    for h in hits {
      let j = h.0
      if j != i && h.1 <= eps {
        let a = if i < j { i } else { j }
        let b = if i < j { j } else { i }
        let key = "\{a}:\{b}"
        if seen.get(key) is None {
          seen[key] = true
          out.push((a, b))
        }
      }
    }
  }
  out
}
