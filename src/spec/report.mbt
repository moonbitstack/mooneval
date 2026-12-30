///|
/// Per-case result row: case id, every score, token count and latency.
#derive(Eq, @debug.Debug, @json.ToJson)
pub(all) struct EvalRow {
  case_id : String
  scores : Array[@moontest.Score]
  tokens : Int32
  latency_us : Double
}

///|
/// Aggregate statistics for one metric across cases: count, passed count, pass rate, mean and sample standard deviation.
#derive(Eq, @debug.Debug, @json.ToJson)
pub(all) struct MetricSummary {
  name : String
  count : Int32
  passed : Int32
  pass_rate : Double
  mean : Double
  std : Double
}

///|
/// Result of an evaluation run: dataset name and fingerprint, rows and per-metric summaries.
#derive(Eq, @debug.Debug, @json.ToJson)
pub(all) struct Report {
  dataset_name : String
  fingerprint : String
  rows : Array[EvalRow]
  summaries : Array[MetricSummary]
}

///|
/// Paired comparison for one metric against a baseline: means, difference, t statistic, p value, confidence interval and flags.
#derive(Eq, @debug.Debug, @json.ToJson)
pub(all) struct RegressionItem {
  metric : String
  baseline_mean : Double
  candidate_mean : Double
  mean_delta : Double
  t_stat : Double
  p_value : Double
  ci_lower : Double
  ci_upper : Double
  significant : Bool
  improved : Bool
}

///|
/// Result of `Report::compare`: the chosen alpha level and one item per metric.
#derive(Eq, @debug.Debug, @json.ToJson)
pub(all) struct RegressionSummary {
  alpha : Double
  items : Array[RegressionItem]
}

///|
fn summarize_rows(rows : Array[EvalRow]) -> Array[MetricSummary] raise Refused {
  if rows.length() == 0 {
    return []
  }
  let order : Array[String] = []
  let vals_by : Map[String, Array[Double]] = Map([])
  let pass_by : Map[String, Int32] = Map([])
  for row in rows {
    for sc in row.scores {
      if !vals_by.contains(sc.name) {
        order.push(sc.name)
        vals_by[sc.name] = []
        pass_by[sc.name] = 0
      }
      vals_by[sc.name].push(sc.value)
      if sc.passed {
        pass_by[sc.name] = pass_by[sc.name] + 1
      }
    }
  }
  let out : Array[MetricSummary] = []
  for mname in order {
    let xs = vals_by[mname]
    let m = @moonstat.mean(xs[:]) catch {
      _ => raise Data("moonstat::mean failed")
    }
    let sd = if xs.length() > 1 {
      @moonstat.std(xs[:], ddof=1) catch {
        _ => 0.0
      }
    } else {
      0.0
    }
    let p = pass_by[mname]
    out.push({
      name: mname,
      count: xs.length(),
      passed: p,
      pass_rate: p.to_double() / xs.length().to_double(),
      mean: m,
      std: sd,
    })
  }
  out
}

///|
/// Look up a `MetricSummary` by metric name via subscript syntax `report[name]`.
#alias("_[_]")
pub fn Report::summary(self : Report, name : String) -> MetricSummary? {
  for s in self.summaries {
    if s.name == name {
      return Some(s)
    }
  }
  None
}

///|
/// Paired statistical comparison against a baseline `Report` using `@moonstat`.
pub fn Report::compare(
  self : Report,
  baseline : Report,
  alpha~ : Double = 0.05,
) -> RegressionSummary raise Refused {
  if self.rows.length() != baseline.rows.length() || self.rows.length() < 2 {
    raise Shape("paired compare requires identical row counts >= 2")
  }
  let metric_names : Array[String] = []
  for s in self.summaries {
    metric_names.push(s.name)
  }
  let items : Array[RegressionItem] = []
  for mname in metric_names {
    let cand_vals : Array[Double] = []
    let base_vals : Array[Double] = []
    for i = 0; i < self.rows.length(); i = i + 1 {
      let mut cv = 0.0
      let mut bv = 0.0
      for sc in self.rows[i].scores {
        if sc.name == mname {
          cv = sc.value
        }
      }
      for sc in baseline.rows[i].scores {
        if sc.name == mname {
          bv = sc.value
        }
      }
      cand_vals.push(cv)
      base_vals.push(bv)
    }
    let diffs : Array[Double] = []
    for i = 0; i < cand_vals.length(); i = i + 1 {
      diffs.push(cand_vals[i] - base_vals[i])
    }
    let base_mean = @moonstat.mean(base_vals[:]) catch {
      _ => raise Data("mean failed")
    }
    let cand_mean = @moonstat.mean(cand_vals[:]) catch {
      _ => raise Data("mean failed")
    }
    let tres = @moonstat.t_test_paired(
      cand_vals[:],
      base_vals[:],
      level=1.0 - alpha,
    ) catch {
      _ => raise Data("t_test_paired failed")
    }
    let ci = @moonstat.mean_ci(diffs[:], level=1.0 - alpha) catch {
      _ => raise Data("mean_ci failed")
    }
    items.push({
      metric: mname,
      baseline_mean: base_mean,
      candidate_mean: cand_mean,
      mean_delta: ci.estimate,
      t_stat: tres.stat,
      p_value: tres.p_value,
      ci_lower: ci.lower,
      ci_upper: ci.upper,
      significant: tres.p_value < alpha,
      improved: ci.estimate > 0.0,
    })
  }
  { alpha, items, }
}

///|
/// Compute interquartile mean with stratified bootstrap CI for `metric_name`
/// delegating directly to `@moonstat/metrics.iqm_bootstrap_ci`.
pub fn Report::iqm_ci(
  self : Report,
  metric_name : String,
  level~ : Double = 0.95,
  n_boot~ : Int32 = 200,
  seed~ : UInt64 = 42UL,
) -> (Double, Double, Double) {
  let vals : Array[Double] = []
  for row in self.rows {
    for sc in row.scores {
      if sc.name == metric_name {
        vals.push(sc.value)
      }
    }
  }
  if vals.length() == 0 {
    return (0.0, 0.0, 0.0)
  }
  let res = @stat_metrics.iqm_bootstrap_ci([vals], level~, n_boot~, seed~) catch {
    _ => return (0.0, 0.0, 0.0)
  }
  (res.iqm, res.ci.lower, res.ci.upper)
}

///|
/// Build OpenTelemetry GenAI attributes for `@moontel` reporting.
pub fn Report::to_otel_attributes(
  self : Report,
  provider~ : String = "moonmuse",
  model~ : String = "eval",
) -> @meter.Attributes {
  let _ = self.dataset_name
  @moontel.gen_ai_client_attributes(
    provider~,
    operation="eval",
    request_model=model,
  )
}

///|
/// Serialize a `Report` as a JSON string.
pub fn Report::to_json_str(self : Report) -> String {
  @moonjson.dumps(@json.ToJson::to_json(self))
}

///|
/// Serialize per-case evaluation rows as newline-delimited JSON.
pub fn Report::to_ndjson(self : Report) -> String {
  let lines : Array[String] = []
  for row in self.rows {
    lines.push(@moonjson.dumps(@json.ToJson::to_json(row)))
  }
  lines.join("\n")
}

///|
/// Serialize a `Report` summary table as CSV.
pub fn Report::to_csv(self : Report) -> String raise Refused {
  let rows : Array[Array[String]] = []
  for s in self.summaries {
    rows.push([
      s.name,
      s.count.to_string(),
      s.passed.to_string(),
      s.pass_rate.to_string(),
      s.mean.to_string(),
      s.std.to_string(),
    ])
  }
  @mooncsv.dumps(
    rows[:],
    headers=["metric", "count", "passed", "pass_rate", "mean", "std"][:],
  ) catch {
    _ => raise Data("CSV serialization failed")
  }
}

///|
/// Render a `Report` summary as a centered GitHub-flavored Markdown table.
pub fn Report::to_markdown(self : Report) -> String {
  let lines : Array[String] = [
    "| Metric | Count | Passed | Pass Rate | Mean | Std |", "| :--: | :--: | :--: | :--: | :--: | :--: |",
  ]
  for s in self.summaries {
    lines.push(
      "| \{s.name} | \{s.count} | \{s.passed} | \{s.pass_rate} | \{s.mean} | \{s.std} |",
    )
  }
  lines.join("\n")
}

///|
/// Return the non-dominated Pareto frontier over `(score, tokens, latency_us)` points
/// maximizing `score` while minimizing `tokens` and `latency_us`.
pub fn pareto_frontier(
  points : ArrayView[(String, Double, Int32, Double)],
) -> Array[String] {
  let out : Array[String] = []
  for i = 0; i < points.length(); i = i + 1 {
    let pi = points[i]
    let mut dominated = false
    for j = 0; j < points.length(); j = j + 1 {
      if i == j {
        continue
      }
      let pj = points[j]
      let better_or_eq = pj.1 >= pi.1 && pj.2 <= pi.2 && pj.3 <= pi.3
      let strictly_better = pj.1 > pi.1 || pj.2 < pi.2 || pj.3 < pi.3
      if better_or_eq && strictly_better {
        dominated = true
        break
      }
    }
    if !dominated {
      out.push(pi.0)
    }
  }
  out
}
