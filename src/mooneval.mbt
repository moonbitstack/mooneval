///|
/// Re-exports `@moontest.Score` and `@moontest.Normalizer` for callers of the root facade.
pub using @moontest {type Score, trait Normalizer}

///|
/// Re-exports core evaluation types, errors, open `Metric` traits, runners and reports from `@spec`.
pub using @spec {
  type Refused,
  type Case,
  type EvalOutput,
  type Dataset,
  type Scorer,
  type AsyncScorer,
  type EvalScore,
  trait Metric,
  trait AsyncMetric,
  type FnMetric,
  type WeightedMetric,
  type GateMetric,
  type EvalConfig,
  type EvalRow,
  type MetricSummary,
  type Report,
  type RegressionItem,
  type RegressionSummary,
  clamp_unit,
  weighted_all,
  min_gate,
  evaluate_sync,
  evaluate_metrics,
  evaluate,
  pareto_frontier,
}

///|
/// Re-exports deterministic equality, tolerance and multi-reference scorers from `@det`.
pub using @det {
  exact_scorer,
  normalized_scorer,
  json_field_scorer,
  contains_scorer,
  numeric_close,
  numeric_close_scorer,
  any_reference,
}

///|
/// Re-exports RAG faithfulness, relevance and cosine similarity scorers from `@rag`.
pub using @rag {
  cosine_sim_scorer,
  rag_faithfulness_scorer,
  rag_relevance_scorer,
}

///|
/// Re-exports trajectory match scorers and matching modes from `@traj`.
pub using @traj {type TrajMode, trajectory_match_scorer, trajectory_mode_scorer}

///|
/// Re-exports LLM-as-Judge scorer from `@judge`.
pub using @judge {llm_judge_scorer}
