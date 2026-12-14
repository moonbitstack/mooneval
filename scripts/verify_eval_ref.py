"""Generate scipy.stats 1.17.1 reference values for ai/mooneval differential tests."""
import json
import numpy as np
from scipy import stats

base = np.array([0.72, 0.65, 0.80, 0.60, 0.75, 0.70], dtype=np.float64)
cand = np.array([0.85, 0.78, 0.88, 0.74, 0.84, 0.81], dtype=np.float64)
diff = cand - base

res = stats.ttest_rel(cand, base)
ci = stats.t.interval(0.95, df=len(diff) - 1, loc=np.mean(diff), scale=stats.sem(diff))

# Trajectory F1: expected = ["search", "read", "write"], actual = ["search", "grep", "read", "summarize"]
# Matches: "search", "read" -> 2; precision = 2/4 = 0.5, recall = 2/3, F1 = 2*(0.5)*(2/3)/(0.5+2/3) = 4/7
prec = 2.0 / 4.0
rec = 2.0 / 3.0
f1 = 2.0 * prec * rec / (prec + rec)

print(json.dumps({
    "mean_delta": float(np.mean(diff)),
    "t_stat": float(res.statistic),
    "p_value": float(res.pvalue),
    "ci_low": float(ci[0]),
    "ci_high": float(ci[1]),
    "traj_f1": f1,
}, indent=2))
