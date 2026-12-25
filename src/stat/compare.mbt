// Statistical significance testing and Benjamini-Hochberg FDR multiple-testing
// adjustment backed by `moonstat`.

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
