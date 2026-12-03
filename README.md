# Data Challenge 04 — Reduced Log Volume and Volume Table

**Author:** Daniyal Hussain · Universidade Federal de Minas Gerais (UFMG) · Forest Mensuration course

## Files

| File | Purpose |
|---|---|
| `00_funcoes_desafio04.R` | Shared functions (reused from Ch02/Ch03 + new for Ch04) |
| `01_parte_a_volume_reduzido.R` | Part A — log segmentation, geometric/Francon volumes |
| `02_parte_b_equacoes_e_rna.R` | Part B — volume equations, ANN, volume table, full inventory |
| `volume_reduzido_toras.csv` | Output of Part A |
| `equacoes_volume.csv`, `tabela_volume.csv`, `volume_povoamento.csv` | Outputs of Part B |

## How to run

1. Download all files into the same folder, alongside `cubagem.xlsx` and `inventa_rio.xlsx`.
2. Edit the CONFIG paths at the top of `01_parte_a_volume_reduzido.R` and `02_parte_b_equacoes_e_rna.R`.
3. Install packages once: `install.packages(c("readxl", "writexl", "nnet"))`
4. Run `01_parte_a_volume_reduzido.R`, then `02_parte_b_equacoes_e_rna.R`.

---

## IMPORTANT: a correction to the assignment's reference formula

The assignment PDF states the Francon (Hoppus) volume formula as:
```
V = (C / 40.000)² × L
```

**This formula is a units error.** Verified algebraically: applying it literally
produces a Francon/Geometric volume ratio of **0.0000785**, not the assignment's
own stated theoretical constant of **π/4 ≈ 0.7854** — off by a factor of exactly
10,000. This is almost certainly a PDF extraction/formatting artifact (the
original source likely had the division by 4 and the cm→m² unit conversion
written separately, which merged incorrectly during PDF text extraction).

**The corrected formula used in this script**, verified to reproduce the exact
theoretical π/4 ratio against the geometric (Huber) volume for every one of the
36 trees:

```
V_Francon (m³) = ((C_cm / 4)² / 10,000) × L_m,   where C_cm = π × D_middle_cm
```

Equivalently, as a single constant:
```
V_Francon = (π² / 160,000) × D_middle_cm² × L_m
```

This was verified against real data: the Francon/Geometric ratio computed this
way equals 0.7853982 for all 36 trees, matching π/4 to 6+ decimal places — an
exact mathematical identity, not an empirical result.

## Key methodological decisions

### 1. Log length and initial height (Part A)

- **Standard log length: 2.0 m** — a typical commercial sawlog length.
- **Initial height: 0.30 m** — the stump (ground to 0.30 m) is deliberately
  **excluded** from the log volume, since it is not harvested as merchantable
  wood. This is a different choice from Challenge 03, where the ground segment
  *was* included in the tree's total real volume — meaning Part A's totals are
  expected to be somewhat lower than Challenge 03's Smalian total for this
  reason alone, on top of any Francon reduction.
- **The last (topmost) log is allowed to be shorter than 2.0 m** rather than
  discarded, so no real volume near the treetop is silently thrown away —
  consistent with the same "don't discard small real segments" philosophy used
  for the ground segment back in Challenge 03.

### 2. Chosen double-entry equation: Spurr

Among the double-entry regression options, **Spurr** (`V = b0 + b1×DAP²×HT`)
had the best fit on this dataset (R² = 0.9888, RMSE = 0.0096 m³ vs.
Schumacher-Hall's R² = 0.9871, RMSE = 0.0103 m³). Spurr was therefore used both
for the final volume estimates and for building the volume table. Note that
Spurr's structure is directly related to the reference-cylinder concept from
Challenge 03's form factor (`DAP²×HT` is literally the cylinder-volume formula
up to a constant) — Spurr is, in effect, fitting a data-driven version of that
same relationship rather than assuming one fixed average form factor.

### 3. ANN architecture

**1 hidden layer, 3 neurons, logistic (sigmoid) activation, linear output.**
Kept deliberately simple given the small sample (36 trees), per the assignment's
explicit guidance to reduce overfitting risk. Inputs (DAP, HT) and the output
(volume) were standardized (mean 0, standard deviation 1) before training,
since DAP (~5–20 cm) and HT (~15–30 m) sit on very different numeric scales.

**Validation:** leave-one-out cross-validation (LOOCV) — the model was trained
36 separate times, each time holding out exactly one tree as the test case, with
standardization computed *only* from the training fold each time (to avoid
leaking information from the held-out tree into the scaling itself). This gives
an honest estimate of real-world performance, rather than the optimistic
estimate you'd get by evaluating the model on the same data it was trained on.

**Overfitting, demonstrated explicitly:** the ANN's *in-sample* performance
(evaluated on its own training data) was R² = 0.9905, RMSE = 0.0089 m³ — but its
honest LOOCV performance was R² = 0.9860, RMSE = 0.0107 m³. This gap is the
overfitting risk made concrete: the model looks noticeably better than it
actually is when judged on data it has already memorized.

### 4. Extrapolation risk — the central limitation of this challenge

The 36 cubed trees (calibration sample) span DBH 5.64–18.74 cm and height
13.6–28.5 m. **44.2% of the 215-tree inventory (95 trees), representing 60.2%
of the stand's total estimated volume, falls outside this range.** All three
volume approaches are extrapolating for the majority of the stand's actual
volume — this is the dominant source of uncertainty in this challenge, well
beyond any differences between the equations/ANN themselves. See the short
report for the full analysis, including a robustness check showing that two
similarly-performing ANN configurations diverge by ~11% in their extrapolated
stand totals, purely due to unconstrained behavior outside the training range.
