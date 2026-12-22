// Lexical overlap metrics and unbiased pass@k estimator for text/code evals.

///|
fn tokenize_ws(text : String) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  for ch in text.to_lower() {
    if ch == ' ' ||
      ch == '\t' ||
      ch == '\n' ||
      ch == '\r' ||
      ch == ',' ||
      ch == '.' ||
      ch == ';' ||
      ch == ':' ||
      ch == '!' ||
      ch == '?' {
      if buf.to_string().length() > 0 {
        out.push(buf.to_string())
        buf.reset()
      }
    } else {
      buf.write_char(ch)
    }
  }
  let tail = buf.to_string()
  if tail.length() > 0 {
    out.push(tail)
  }
  out
}

///|
/// Unigram token F1 overlap in `[0.0, 1.0]`.
pub fn token_f1(candidate : String, reference : String) -> Double {
  let c_toks = tokenize_ws(candidate)
  let r_toks = tokenize_ws(reference)
  if c_toks.length() == 0 && r_toks.length() == 0 {
    return 1.0
  }
  if c_toks.length() == 0 || r_toks.length() == 0 {
    return 0.0
  }
  let counts : Map[String, Int32] = Map([])
  for t in r_toks {
    counts.set(t, counts.get(t).unwrap_or(0) + 1)
  }
  let mut common : Int32 = 0
  for t in c_toks {
    let rem = counts.get(t).unwrap_or(0)
    if rem > 0 {
      common = common + 1
      counts.set(t, rem - 1)
    }
  }
  if common == 0 {
    return 0.0
  }
  let prec = common.to_double() / c_toks.length().to_double()
  let rec = common.to_double() / r_toks.length().to_double()
  2.0 * prec * rec / (prec + rec)
}

///|
/// Longest-common-subsequence ROUGE-L F1 score in `[0.0, 1.0]`.
pub fn rouge_l(candidate : String, reference : String) -> Double {
  let c = tokenize_ws(candidate)
  let r = tokenize_ws(reference)
  if c.length() == 0 && r.length() == 0 {
    return 1.0
  }
  if c.length() == 0 || r.length() == 0 {
    return 0.0
  }
  let n = r.length()
  let prev = Array::make(n + 1, 0)
  let curr = Array::make(n + 1, 0)
  for i = 0; i < c.length(); i = i + 1 {
    curr[0] = 0
    for j = 0; j < n; j = j + 1 {
      curr[j + 1] = if c[i] == r[j] {
        prev[j] + 1
      } else if prev[j + 1] >= curr[j] {
        prev[j + 1]
      } else {
        curr[j]
      }
    }
    for j = 0; j <= n; j = j + 1 {
      prev[j] = curr[j]
    }
  }
  let lcs = prev[n]
  if lcs == 0 {
    return 0.0
  }
  let prec = lcs.to_double() / c.length().to_double()
  let rec = lcs.to_double() / r.length().to_double()
  2.0 * prec * rec / (prec + rec)
}

///|
/// Smoothed corpus-free BLEU-1..N (default `max_n=4`) with brevity penalty.
pub fn bleu(
  candidate : String,
  reference : String,
  max_n~ : Int32 = 4,
) -> Double {
  let c = tokenize_ws(candidate)
  let r = tokenize_ws(reference)
  if c.length() == 0 {
    return 0.0
  }
  let n_lim = if max_n < 1 { 1 } else if max_n > 4 { 4 } else { max_n }
  let eff_n = if c.length() < n_lim.to_int() {
    c.length()
  } else {
    n_lim.to_int()
  }
  if eff_n == 0 {
    return 0.0
  }
  let mut log_sum = 0.0
  for n = 1; n <= eff_n; n = n + 1 {
    if r.length() < n {
      log_sum = log_sum + @math.ln(1.0 / (c.length().to_double() + 1.0))
      continue
    }
    let ref_ng : Map[String, Int32] = Map([])
    for i = 0; i <= r.length() - n; i = i + 1 {
      let key = r[i:i + n].to_owned().join(" ")
      ref_ng.set(key, ref_ng.get(key).unwrap_or(0) + 1)
    }
    let mut clipped : Int32 = 0
    let total = c.length() - n + 1
    for i = 0; i < total; i = i + 1 {
      let key = c[i:i + n].to_owned().join(" ")
      let rem = ref_ng.get(key).unwrap_or(0)
      if rem > 0 {
        clipped = clipped + 1
        ref_ng.set(key, rem - 1)
      }
    }
    let p = (clipped.to_double() + 1.0) / (total.to_double() + 1.0)
    log_sum = log_sum + @math.ln(p)
  }
  let bp = if c.length() > r.length() {
    1.0
  } else {
    @math.exp(1.0 - r.length().to_double() / c.length().to_double())
  }
  bp * @math.exp(log_sum / eff_n.to_double())
}

///|
/// Normalized Levenshtein similarity in `[0.0, 1.0]`.
pub fn edit_sim(a : String, b : String) -> Double {
  let ca = a.to_array()
  let cb = b.to_array()
  let m = ca.length()
  let n = cb.length()
  if m == 0 && n == 0 {
    return 1.0
  }
  if m == 0 || n == 0 {
    return 0.0
  }
  let prev = Array::make(n + 1, 0)
  let curr = Array::make(n + 1, 0)
  for j = 0; j <= n; j = j + 1 {
    prev[j] = j
  }
  for i = 0; i < m; i = i + 1 {
    curr[0] = i + 1
    for j = 0; j < n; j = j + 1 {
      let cost = if ca[i] == cb[j] { 0 } else { 1 }
      let del = prev[j + 1] + 1
      let ins = curr[j] + 1
      let sub = prev[j] + cost
      let mut best = del
      if ins < best {
        best = ins
      }
      if sub < best {
        best = sub
      }
      curr[j + 1] = best
    }
    for j = 0; j <= n; j = j + 1 {
      prev[j] = curr[j]
    }
  }
  let max_len = if m >= n { m } else { n }
  1.0 - prev[n].to_double() / max_len.to_double()
}

///|
/// Numerically stable unbiased estimator `pass@k = 1 - C(n - c, k) / C(n, k)`
/// (Chen et al., Codex / HumanEval).
pub fn pass_at_k(n : Int32, c : Int32, k : Int32) -> Double {
  if n <= 0 || k <= 0 || c <= 0 {
    return 0.0
  }
  if n - c < k {
    return 1.0
  }
  let mut prod = 1.0
  let start = n - c + 1
  for i = start; i <= n; i = i + 1 {
    prod = prod * (1.0 - k.to_double() / i.to_double())
  }
  let res = 1.0 - prod
  if res < 0.0 {
    0.0
  } else if res > 1.0 {
    1.0
  } else {
    res
  }
}
