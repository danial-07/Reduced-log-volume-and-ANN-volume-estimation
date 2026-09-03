# Short Report — Reduced Log Volume and Volume Table (Stand 8, Eucalyptus)

## Part A — Real volume vs. Francon volume

### Does the observed ratio approach the theoretical constant π/4?

**The Francon/Geometric ratio matches π/4 (0.7854) exactly, for all 36 trees,
with essentially zero variance (std. dev. = 1.8×10⁻¹⁶ — floating-point noise).**
This is not a research finding — it's a pure mathematical identity, since the
Francon formula is algebraically derived from the geometric formula by a
constant factor. It served here mainly as a validation check on the
implementation (see README for the formula correction this depended on).

**The practically meaningful comparison is Francon vs. the tree's real total
volume (Smalian, Challenge 03):**

| Statistic | Francon/Real ratio |
|---|---|
| Mean | 0.747 |
| Min | 0.671 (Tree 1586, the smallest tree) |
| Max | 0.762 |
| Std. dev. | 0.018 |

**Stand totals:**

| Volume type | Total (m³) |
|---|---|
| Real (Smalian, Ch03) | 8.3216 |
| Geometric (Part A, logs) | 7.9730 |
| Francon | 6.2620 |

### Are there deviations from the pure π/4 relationship, and what causes them?

Yes — the Francon/Real ratio averages 0.747, noticeably below the pure
theoretical 0.7854. This gap has two separate, stackable causes:

1. **The stump exclusion** (0–0.30 m, per our Part A convention) removes real
   volume that Challenge 03's total *did* include — an unavoidable, deliberate
   difference in scope, not an error.
2. **Log-segmentation coarseness**: dividing the continuous, closely-measured
   Smalian profile into just a handful of 2 m logs, each represented by one
   interpolated midpoint diameter, loses some of the fine taper detail the
   original Smalian calculation captured. The Geometric/Real ratio (7.973/8.322
   = 0.958) isolates this effect alone — roughly a 4% volume loss from
   segmentation coarseness, before any Francon reduction is applied.

**The smallest trees show the largest deviations** (Tree 1586: ratio 0.671,
well below the 0.747 average) — consistent with the same pattern already seen
in Challenge 03's Smalian/Huber comparison: fewer, proportionally larger log
segments relative to a small tree's total size means each segment's shape
assumption has a bigger relative impact on the total.

### Why does the timber industry use Francon volume instead of real or geometric volume?

Three practical reasons converge here:
1. **It bakes in expected sawing loss automatically** — a circular log can
   never yield a square-sectioned board without losing the curved "corner"
   material; Francon volume prices logs based on what's actually recoverable,
   not the full round volume.
2. **It's simple and field-practical** — historically based on circumference
   (measurable with a simple tape wrapped around the log), rather than
   requiring precise diameter calipers.
3. **It's a standardized, auditable reference** — regulatory bodies (e.g.,
   IBAMA in Brazil) need one universally agreed formula so timber transactions
   and taxation are consistent and comparable across the entire industry,
   rather than each transaction negotiating its own volume definition.

---

## Part B — Volume equations vs. Artificial Neural Network

### Model comparison

| Model | R² | RMSE (m³) |
|---|---|---|
| Single-entry (V ~ DAP²) | 0.9814 | 0.01237 |
| Spurr (double-entry) | **0.9888** | **0.00960** |
| Schumacher-Hall (double-entry) | 0.9871 | 0.01032 |
| ANN, Leave-One-Out CV | 0.9860 | 0.01074 |
| ANN, in-sample (optimistic) | 0.9905 | 0.00885 |

**Spurr was chosen as the best double-entry equation**, marginally
outperforming Schumacher-Hall on both R² and RMSE.

### Does the ANN outperform the regression equations?

**No — under honest (LOOCV) evaluation, the ANN does not outperform Spurr, and
is roughly comparable to Schumacher-Hall.** This is a genuinely important
result: with only 36 training trees, the ANN's extra flexibility doesn't
translate into better real-world predictive accuracy than a well-chosen,
simple regression equation.

**The overfitting risk is directly visible by comparing the ANN's two reported
performances:** in-sample R² = 0.9905 vs. honest LOOCV R² = 0.9860 — the model
looks meaningfully better than it actually is when evaluated on data it has
already seen during training. This is exactly the risk the assignment asked to
be discussed explicitly, and it's why LOOCV (not in-sample fit) is the number
that should be trusted and reported as the ANN's real performance.

### Applying all three approaches to the 215-tree inventory

| Approach | Total stand volume (m³) |
|---|---|
| Single-entry | 56.14 |
| Double-entry (Spurr) | 58.72 |
| ANN | 58.53 |

**Double-entry and ANN converge closely** (58.72 vs. 58.53 m³, ~0.3% apart) —
both use the same two inputs (DAP and height) and were both validated as
strong fits, so this convergence is reassuring. **Single-entry sits noticeably
lower** (56.14 m³, about 4.4–4.6% below the other two) — consistent with its
weaker individual-tree fit (higher RMSE) and its inability to distinguish
between two trees of the same DBH but different heights.

### A real reliability problem, found by testing rather than assumed

**The single-entry equation produces a negative volume (−0.0061 m³) for the
smallest tree in the inventory** (DBH = 5.05 cm). This happens because that
tree's diameter falls *below* the minimum DBH in the 36-tree calibration
sample (5.64 cm) — the linear equation `V = b0 + b1×DAP²` has a negative
intercept, and extrapolating it below the range it was fitted on produces a
physically impossible result. Neither Spurr nor the ANN produced any negative
volumes for the same tree, though both were still extrapolating slightly
beyond their own calibration range (the inventory's DBH also exceeds the
cubed sample's maximum of 18.74 cm, up to 22.09 cm). This is a concrete,
data-driven illustration of why applying an equation fitted on a
36-tree sample to a wider 215-tree inventory carries real extrapolation risk —
not a hypothetical concern.

### Does using estimated (rather than measured) height introduce relevant error?

| Group | Single-entry (mean) | Double-entry (mean) | ANN (mean) |
|---|---|---|---|
| Measured height (n=109) | 0.2669 | 0.2785 | 0.2784 |
| Estimated height (n=106) | 0.2551 | 0.2675 | 0.2659 |

Since the single-entry equation doesn't use height at all, its small
difference between groups (0.2669 vs. 0.2551) simply reflects that trees with
measured height (interior rows) happen to have somewhat different average DBH
than trees with estimated height (border rows) — not an effect of the height
estimation itself. For the two height-dependent approaches (double-entry and
ANN), the gap between measured- and estimated-height groups is modest and
similar in size to the single-entry equation's own group gap, suggesting the
Challenge 02 hypsometric model's estimation error is not introducing a large
*additional* distortion on top of the natural DBH difference between these
two tree groups — a reassuring sign that the earlier hypsometric modeling
work is holding up well when used downstream for volume estimation.

### The bigger issue: most of the stand's volume falls outside the training sample's range

This is the most consequential finding in Part B, and it is **not** about
measured-vs-estimated height at all — it holds equally for both groups.

**The 36 cubed trees span DBH 5.64–18.74 cm and height 13.6–28.5 m.** Checking
every tree in the 215-tree inventory against that range:

| | Count | % of trees | Volume (Spurr) | % of stand volume |
|---|---|---|---|---|
| Within calibration range | 120 | 55.8% | 23.34 m³ | 39.8% |
| **Outside calibration range** | **95** | **44.2%** | **35.38 m³** | **60.2%** |

**Nearly half the trees — and 60% of the stand's total estimated volume — come
from trees whose size the volume equations were never actually calibrated
for.** All three approaches are extrapolating for the majority of the stand's
volume, not just a handful of edge cases.

Critically, this is **not caused by the hypsometric height estimation**: of the
95 out-of-range trees, 52 (55%) actually have *measured* height, not estimated
— slightly higher than the inventory's overall 50.7% measured rate. The
mismatch is a **sampling design issue upstream of Challenge 04 entirely**: the
36 trees selected for destructive cubic measurement in Challenge 03 evidently
skewed toward smaller individuals than the standing inventory's actual size
distribution — likely because felling large, valuable trees purely for
calibration purposes is intentionally minimized in real destructive-sampling
campaigns, but the practical consequence is a calibration sample that
under-represents the stand's true upper size range.

### A robustness check on the ANN's extrapolation behavior

Since so much of the inventory requires extrapolation, and neural networks
have no guaranteed "graceful" extrapolation behavior (unlike a fixed
mathematical formula), a second ANN was independently trained (different
architecture: 4 hidden neurons instead of 3, different software
implementation) as a robustness check. **Its leave-one-out performance on the
36 training trees was nearly identical to the primary model** (R² = 0.984 vs.
0.986), but **when applied to the full inventory, its predicted stand total
came out 11% higher** than the primary ANN (64.98 m³ vs. 58.53 m³) — driven
almost entirely by wildly different extrapolated predictions for the same
handful of largest, out-of-range trees (one large tree's predicted volume
differed by as much as 57% between the two networks, despite both networks
fitting the training data almost equally well).

**This is a concrete demonstration, not a theoretical concern:** two ANN
configurations that are statistically indistinguishable on the training data
can diverge substantially once asked to extrapolate — because nothing in an
ANN's training process constrains its behavior outside the region it was
shown. The regression equations (Spurr, Schumacher-Hall) don't share this
weakness to the same degree: their extrapolation, while still not guaranteed
to be *accurate*, is at least **deterministic and mathematically predictable**
for any given input, rather than an artifact of a specific network's random
training path.

### Practical recommendation

Given that 60% of this stand's volume requires extrapolation beyond the
calibration sample, the single most valuable methodological improvement here
would not be a better volume equation or a fancier ANN — it would be
**re-selecting the cubed calibration sample to actually span the full DBH/
height range present in the standing inventory**, particularly by including
more large-diameter trees. Until that is corrected, all three approaches'
estimates for the stand's largest trees (which disproportionately drive total
volume) should be treated with real caution regardless of which method
"wins" on paper.
