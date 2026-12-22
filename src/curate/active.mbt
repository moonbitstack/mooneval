// Greedy k-center coreset selection maximizing embedding space coverage.

///|
/// Select `budget` representative sample indices using greedy farthest-first
/// traversal (k-center coreset).
pub fn select_coreset(
  embeddings : ArrayView[Array[Double]],
  budget : Int32,
) -> Array[Int32] {
  let n = embeddings.length()
  if n == 0 || budget <= 0 {
    return []
  }
  let k = if budget > n { n } else { budget }
  let chosen : Array[Int32] = [0]
  let selected = Array::make(n, false)
  selected[0] = true
  let min_dist = Array::make(n, 0.0)
  for i = 0; i < n; i = i + 1 {
    min_dist[i] = l2_dist(embeddings[i], embeddings[0])
  }
  while chosen.length() < k {
    let mut best_idx = -1
    let mut best_d = -1.0
    for i = 0; i < n; i = i + 1 {
      if !selected[i] && min_dist[i] > best_d {
        best_d = min_dist[i]
        best_idx = i
      }
    }
    if best_idx < 0 {
      break
    }
    selected[best_idx] = true
    chosen.push(best_idx)
    for i = 0; i < n; i = i + 1 {
      if !selected[i] {
        let d = l2_dist(embeddings[i], embeddings[best_idx])
        if d < min_dist[i] {
          min_dist[i] = d
        }
      }
    }
  }
  chosen
}
