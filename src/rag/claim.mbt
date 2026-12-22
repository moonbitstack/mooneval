// Fine-grained atomic claim attribution, hallucination rate, and noise sensitivity.

///|
/// Split a response into atomic declarative statements on sentence delimiters.
pub fn split_claims(text : String) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  for ch in text {
    if ch == '.' || ch == '!' || ch == '?' || ch == '\n' || ch == ';' {
      let s = buf.to_string().trim().to_owned()
      if s.length() > 0 {
        out.push(s)
      }
      buf.reset()
    } else {
      buf.write_char(ch)
    }
  }
  let tail = buf.to_string().trim().to_owned()
  if tail.length() > 0 {
    out.push(tail)
  }
  out
}

///|
fn words_set(text : String) -> Map[String, Bool] {
  let m : Map[String, Bool] = Map([])
  let buf = StringBuilder()
  for ch in text.to_lower() {
    if ch == ' ' ||
      ch == '\t' ||
      ch == '\n' ||
      ch == ',' ||
      ch == '.' ||
      ch == ':' ||
      ch == ';' ||
      ch == '(' ||
      ch == ')' ||
      ch == '[' ||
      ch == ']' {
      let w = buf.to_string()
      if w.length() > 1 {
        m.set(w, true)
      }
      buf.reset()
    } else {
      buf.write_char(ch)
    }
  }
  let w = buf.to_string()
  if w.length() > 1 {
    m.set(w, true)
  }
  m
}

///|
/// Return the fraction of atomic claims unsupported by `contexts` together with
/// the list of unsupported claim strings.
pub fn hallucination(
  answer : String,
  contexts : ArrayView[String],
  support_threshold~ : Double = 0.5,
) -> (Double, Array[String]) {
  let claims = split_claims(answer)
  if claims.length() == 0 {
    return (0.0, [])
  }
  let ctx_words : Map[String, Bool] = Map([])
  for c in contexts {
    for kv in words_set(c) {
      ctx_words.set(kv.0, true)
    }
  }
  let unsupported : Array[String] = []
  for claim in claims {
    let cw = words_set(claim)
    if cw.length() == 0 {
      continue
    }
    let mut hit = 0
    for kv in cw {
      if ctx_words.contains(kv.0) {
        hit = hit + 1
      }
    }
    let ratio = hit.to_double() / cw.length().to_double()
    if ratio < support_threshold {
      unsupported.push(claim)
    }
  }
  (unsupported.length().to_double() / claims.length().to_double(), unsupported)
}

///|
/// Fraction of cited bracket indices (`[0]`, `[1]`, ...) that exist inside
/// `0 ..< context_count` and are non-empty.
pub fn citation_precision(
  citations : ArrayView[Int32],
  context_count : Int32,
) -> Double {
  if citations.length() == 0 {
    return 1.0
  }
  if context_count <= 0 {
    return 0.0
  }
  let mut valid = 0
  for idx in citations {
    if idx >= 0 && idx < context_count {
      valid = valid + 1
    }
  }
  valid.to_double() / citations.length().to_double()
}

///|
/// Drop in evaluation score after injecting distractor context chunks, clamped
/// to `[0.0, 1.0]`.
pub fn noise_sensitivity(clean_score : Double, noisy_score : Double) -> Double {
  let drop = clean_score - noisy_score
  if drop < 0.0 {
    0.0
  } else if drop > 1.0 {
    1.0
  } else {
    drop
  }
}
