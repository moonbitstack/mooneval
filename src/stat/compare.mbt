// Statistical significance testing, Welch/Wilcoxon/McNemar/IQM and BH-FDR control backed by `moonstat`.

///|
/// Adjust raw `p_values` with Benjamini-Hochberg FDR control and return
/// `(adjusted_p, significant)` pairs at significance level `alpha`.
pub fn fdr_adjust(
  p_values : ArrayView[Double],
  alpha~ : Double = 0.05,
) -> Array[(Double, Bool)] raise @stat_spec.Refused {
  let adj = @moonstat.adjust_pvalues(p_values)
  let out : Array[(Double, Bool)] = []
  for p in adj {
    out.push((p, p < alpha))
  }
  out
}

///|
/// Run a paired t-test and Cohen's d effect size comparing `candidate` against
/// `baseline`, returning `(mean_delta, p_value, cohens_d, significant)`.
pub fn paired_effect(
  candidate : ArrayView[Double],
  baseline : ArrayView[Double],
  alpha~ : Double = 0.05,
) -> (Double, Double, Double, Bool) raise @stat_spec.Refused {
  let tres = @moonstat.t_test_paired(candidate, baseline, level=1.0 - alpha)
  let c_mean = @moonstat.mean(candidate)
  let b_mean = @moonstat.mean(baseline)
  let d = @moonstat.cohens_d(candidate, baseline)
  (c_mean - b_mean, tres.p_value, d, tres.p_value < alpha)
}

///|
/// Two-sample Welch t-test returning `(mean_delta, t_stat, p_value, significant)`.
pub fn welch_test(
  candidate : ArrayView[Double],
  baseline : ArrayView[Double],
  alpha~ : Double = 0.05,
) -> (Double, Double, Double, Bool) raise @stat_spec.Refused {
  let tres = @moonstat.t_test_ind(
    candidate,
    baseline,
    equal_var=false,
    level=1.0 - alpha,
  )
  let c_mean = @moonstat.mean(candidate)
  let b_mean = @moonstat.mean(baseline)
  (c_mean - b_mean, tres.stat, tres.p_value, tres.p_value < alpha)
}

///|
/// Non-parametric Wilcoxon signed-rank test on paired evaluation scores delegated to `@moonstat.wilcoxon_signed_rank`.
pub fn wilcoxon_test(
  candidate : ArrayView[Double],
  baseline : ArrayView[Double],
  alpha~ : Double = 0.05,
) -> (Double, Double, Bool) raise @stat_spec.Refused {
  let res = @moonstat.wilcoxon_signed_rank(candidate, ys=baseline)
  (res.stat, res.p_value, res.p_value < alpha)
}

///|
/// Compute the interquartile mean (IQM) and stratified bootstrap CI via `@moonstat/metrics`.
pub fn iqm_summary(
  scores : ArrayView[Double],
  level~ : Double = 0.95,
  n_boot~ : Int32 = 200,
  seed~ : UInt64 = 42UL,
) -> (Double, Double, Double) raise @stat_spec.Refused {
  let res = @stat_metrics.iqm_bootstrap_ci(
    [scores.to_owned()],
    level~,
    n_boot~,
    seed~,
  )
  (res.iqm, res.ci.lower, res.ci.upper)
}

///|
/// Paired binary McNemar test on pass/fail arrays delegated to `@moonstat.mcnemar_test`.
pub fn mcnemar_test(
  cand_pass : ArrayView[Bool],
  base_pass : ArrayView[Bool],
  alpha~ : Double = 0.05,
) -> (Double, Double, Bool) raise @stat_spec.Refused {
  let n = if cand_pass.length() < base_pass.length() {
    cand_pass.length()
  } else {
    base_pass.length()
  }
  let mut b : Int32 = 0
  let mut c : Int32 = 0
  for i = 0; i < n; i = i + 1 {
    match (cand_pass[i], base_pass[i]) {
      (true, false) => b = b + 1
      (false, true) => c = c + 1
      _ => ()
    }
  }
  let res = @moonstat.mcnemar_test(b, c)
  (res.stat, res.p_value, res.p_value < alpha)
}
