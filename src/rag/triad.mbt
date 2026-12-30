// RAGAS four-pillar evaluation metrics and lexical cosine similarity.

///|
/// Scorer computing bag-of-words cosine similarity between expected and output text; passes at or above `threshold`.
pub fn cosine_sim_scorer(
  threshold~ : Double = 0.5,
  name~ : String = "cosine_sim",
) -> @spec.Scorer {
  (c, out) => {
    match c.expected {
      None =>
        { name, value: 0.0, passed: false, reason: Some("missing expected"), }
      Some(exp) => {
        let wa = @spec.tokenize_words(@spec.json_text(exp))
        let wb = @spec.tokenize_words(@spec.json_text(out.output))
        let ca : Map[String, Double] = Map([])
        let cb : Map[String, Double] = Map([])
        for w in wa {
          ca[w] = ca.get(w).unwrap_or(0.0) + 1.0
        }
        for w in wb {
          cb[w] = cb.get(w).unwrap_or(0.0) + 1.0
        }
        let mut dot = 0.0
        let mut na = 0.0
        let mut nb = 0.0
        for k, va in ca {
          na = na + va * va
          dot = dot + va * cb.get(k).unwrap_or(0.0)
        }
        for _, vb in cb {
          nb = nb + vb * vb
        }
        let sim = if na == 0.0 || nb == 0.0 {
          0.0
        } else {
          dot / (na.sqrt() * nb.sqrt())
        }
        {
          name,
          value: sim,
          passed: sim >= threshold,
          reason: if sim >= threshold {
            None
          } else {
            Some("below threshold")
          },
        }
      }
    }
  }
}

///|
/// Fraction of answer content tokens grounded in the retrieved context.
pub fn rag_faithfulness_scorer(
  threshold~ : Double = 0.5,
  name~ : String = "rag_faithfulness",
) -> @spec.Scorer {
  (c, out) => {
    let ctx_src = if out.context.length() > 0 { out.context } else { c.context }
    if ctx_src.length() == 0 {
      return { name, value: 0.0, passed: false, reason: Some("no context"), }
    }
    let ctx_set : Map[String, Bool] = Map([])
    for doc in ctx_src {
      for w in @spec.tokenize_words(doc) {
        ctx_set[w] = true
      }
    }
    let ans_words = @spec.tokenize_words(@spec.json_text(out.output))
    if ans_words.length() == 0 {
      return { name, value: 0.0, passed: false, reason: Some("empty answer"), }
    }
    let mut grounded = 0
    for w in ans_words {
      if ctx_set.contains(w) {
        grounded = grounded + 1
      }
    }
    let score = grounded.to_double() / ans_words.length().to_double()
    {
      name,
      value: score,
      passed: score >= threshold,
      reason: if score >= threshold {
        None
      } else {
        Some("ungrounded tokens")
      },
    }
  }
}

///|
/// Fraction of query keywords covered by retrieved context.
pub fn rag_relevance_scorer(
  threshold~ : Double = 0.5,
  name~ : String = "rag_relevance",
) -> @spec.Scorer {
  (c, out) => {
    let ctx_src = if out.context.length() > 0 { out.context } else { c.context }
    if ctx_src.length() == 0 {
      return { name, value: 0.0, passed: false, reason: Some("no context"), }
    }
    let ctx_set : Map[String, Bool] = Map([])
    for doc in ctx_src {
      for w in @spec.tokenize_words(doc) {
        ctx_set[w] = true
      }
    }
    let q_words = @spec.tokenize_words(@spec.json_text(c.input))
    if q_words.length() == 0 {
      return { name, value: 1.0, passed: true, reason: None, }
    }
    let mut hit = 0
    for w in q_words {
      if ctx_set.contains(w) {
        hit = hit + 1
      }
    }
    let score = hit.to_double() / q_words.length().to_double()
    {
      name,
      value: score,
      passed: score >= threshold,
      reason: if score >= threshold {
        None
      } else {
        Some("low relevance")
      },
    }
  }
}

///|
/// Rank-sensitive Average Precision (`ContextPrecision`) over retrieved chunks.
/// A chunk is marked relevant when its keyword overlap with `reference` reaches `overlap_threshold`.
pub fn context_precision(
  contexts : ArrayView[String],
  reference : String,
  overlap_threshold~ : Double = 0.25,
) -> Double {
  if contexts.length() == 0 {
    return 0.0
  }
  let ref_words = words_set(reference)
  if ref_words.length() == 0 {
    return 1.0
  }
  let mut rel_seen = 0
  let mut ap_sum = 0.0
  for i = 0; i < contexts.length(); i = i + 1 {
    let cw = words_set(contexts[i])
    let mut hit = 0
    for kv in ref_words {
      if cw.contains(kv.0) {
        hit = hit + 1
      }
    }
    let ratio = hit.to_double() / ref_words.length().to_double()
    if ratio >= overlap_threshold {
      rel_seen = rel_seen + 1
      ap_sum = ap_sum + rel_seen.to_double() / (i + 1).to_double()
    }
  }
  if rel_seen == 0 {
    0.0
  } else {
    ap_sum / rel_seen.to_double()
  }
}

///|
/// Fraction of reference atomic claims supported by at least one retrieved context chunk (`ContextRecall`).
pub fn context_recall(
  reference : String,
  contexts : ArrayView[String],
  support_threshold~ : Double = 0.5,
) -> Double {
  let claims = split_claims(reference)
  if claims.length() == 0 {
    return 1.0
  }
  let (halluc_rate, _) = hallucination(reference, contexts, support_threshold~)
  @spec.clamp_unit(1.0 - halluc_rate)
}

///|
/// Answer relevancy score comparing query tokens against answer tokens (or embedding cosine when vectors are passed).
pub fn answer_relevancy(query : String, answer : String) -> Double {
  let qw = @spec.tokenize_words(query)
  let aw = @spec.tokenize_words(answer)
  if qw.length() == 0 {
    return 1.0
  }
  if aw.length() == 0 {
    return 0.0
  }
  let aset : Map[String, Bool] = Map([])
  for w in aw {
    aset[w] = true
  }
  let mut hit = 0
  for w in qw {
    if aset.contains(w) {
      hit = hit + 1
    }
  }
  hit.to_double() / qw.length().to_double()
}

///|
/// Embedding-based answer relevancy using `@dist.cos`.
pub fn answer_relevancy_vec(
  query_vec : ArrayView[Double],
  answer_vec : ArrayView[Double],
) -> Double {
  if query_vec.length() != answer_vec.length() {
    return 0.0
  }
  let sim = 1.0 - @dist.cos(query_vec, answer_vec)
  @spec.clamp_unit((sim + 1.0) * 0.5)
}

///|
/// Four-pillar RAGAS composite score averaging faithfulness, answer relevancy, context precision and context recall.
#derive(Eq, @debug.Debug)
pub(all) struct RagasScore {
  faithfulness : Double
  answer_relevancy : Double
  context_precision : Double
  context_recall : Double
  overall : Double
}

///|
/// Compute the four-pillar `RagasScore` for a single `(query, answer, reference, contexts)` sample.
pub fn ragas_score(
  query : String,
  answer : String,
  reference : String,
  contexts : ArrayView[String],
) -> RagasScore {
  let (halluc, _) = hallucination(answer, contexts)
  let faith = @spec.clamp_unit(1.0 - halluc)
  let rel = answer_relevancy(query, answer)
  let prec = context_precision(contexts, reference)
  let rec = context_recall(reference, contexts)
  let overall = (faith + rel + prec + rec) * 0.25
  {
    faithfulness: faith,
    answer_relevancy: rel,
    context_precision: prec,
    context_recall: rec,
    overall,
  }
}

///|
/// Open `@spec.Metric` adapter wrapping the four-pillar RAGAS evaluator.
pub struct RagTriadMetric {
  label : String
  threshold : Double
}

///|
/// Construct a `RagTriadMetric` usable directly with `@spec.evaluate_metrics`.
pub fn RagTriadMetric::new(
  threshold~ : Double = 0.5,
  name~ : String = "ragas_triad",
) -> RagTriadMetric {
  { label: name, threshold, }
}

///|
pub impl @spec.Metric for RagTriadMetric with fn name(self) {
  self.label
}

///|
pub impl @spec.Metric for RagTriadMetric with fn score(self, c, out) {
  let ctx_src = if out.context.length() > 0 { out.context } else { c.context }
  let query = @spec.json_text(c.input)
  let answer = @spec.json_text(out.output)
  let reference = match c.expected {
    Some(e) => @spec.json_text(e)
    None => query
  }
  let r = ragas_score(query, answer, reference, ctx_src[:])
  let ok = r.overall >= self.threshold
  @spec.EvalScore::new(
    self.label,
    r.overall,
    ok,
    reason?=if ok { None } else { Some("ragas overall < threshold") },
    subscores=[
      {
        name: "faithfulness",
        value: r.faithfulness,
        passed: r.faithfulness >= self.threshold,
        reason: None,
      },
      {
        name: "answer_relevancy",
        value: r.answer_relevancy,
        passed: r.answer_relevancy >= self.threshold,
        reason: None,
      },
      {
        name: "context_precision",
        value: r.context_precision,
        passed: r.context_precision >= self.threshold,
        reason: None,
      },
      {
        name: "context_recall",
        value: r.context_recall,
        passed: r.context_recall >= self.threshold,
        reason: None,
      },
    ],
  )
}
