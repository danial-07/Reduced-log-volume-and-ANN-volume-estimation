# =============================================================================
# 02_parte_b_equacoes_e_rna.R
#
# DATA CHALLENGE 04 -- PART B
# Volume equations (single-entry, double-entry) and Artificial Neural Network
#
# Fits volume equations from the 36 cubed trees, trains and validates an ANN
# (leave-one-out cross-validation), builds a double-entry volume table, and
# applies all three approaches to the full 215-tree inventory (filling
# missing heights via the Challenge 02 hypsometric relationship).
#
# HOW TO USE:
#   1. Edit the CONFIG paths below.
#   2. Run: Rscript 02_parte_b_equacoes_e_rna.R
#
# Requires: readxl, writexl, nnet
#   install.packages(c("readxl", "writexl", "nnet"))
# =============================================================================

# =============================================================================
# CONFIG -- edit these four lines to match your computer
# =============================================================================
CUBAGEM_FILE  <- "C:/Users/DANIYAL HUSSAIN/Desktop/2 semester (2026)/semester 2 (2026)/Forest Management (Cristian)/4.Desafio volume reduzido e volume estimado/Data/cubagem.xlsx"          # <-- change this
INVENTARIO_FILE <- "C:/Users/DANIYAL HUSSAIN/Desktop/2 semester (2026)/semester 2 (2026)/Forest Management (Cristian)/4.Desafio volume reduzido e volume estimado/Data/inventário.xlsx"     # <-- change this
OUT_DIR       <- "C:/Users/DANIYAL HUSSAIN/Desktop/2 semester (2026)/semester 2 (2026)/Forest Management (Cristian)/4.Desafio volume reduzido e volume estimado/outputs"                 # <-- change this
FUNCOES_FILE  <- "C:/Users/DANIYAL HUSSAIN/Desktop/2 semester (2026)/semester 2 (2026)/Forest Management (Cristian)/4.Desafio volume reduzido e volume estimado/Scripts/00_funcoes_desafio04.R" # <-- change this
# =============================================================================

if (!requireNamespace("readxl", quietly = TRUE)) install.packages("readxl")
if (!requireNamespace("writexl", quietly = TRUE)) install.packages("writexl")
if (!requireNamespace("nnet", quietly = TRUE)) install.packages("nnet")
library(readxl)
library(writexl)
library(nnet)

if (!dir.exists(OUT_DIR)) dir.create(OUT_DIR, recursive = TRUE)
for (f in c(CUBAGEM_FILE, INVENTARIO_FILE, FUNCOES_FILE)) {
  if (!file.exists(f)) stop(paste0("File not found:\n", f))
}

source(FUNCOES_FILE)

set.seed(42)  # reproducibility for the ANN's random initial weights

# -----------------------------------------------------------------------
# 1. Build the 36-tree calibration dataset (DAP, HT, real volume)
# -----------------------------------------------------------------------
cat("Loading cubagem file:", CUBAGEM_FILE, "\n")
dados_cub <- read_excel(CUBAGEM_FILE)
names(dados_cub)[names(dados_cub) == "Talhão"] <- "Talhao"

arvores_cub <- sort(unique(dados_cub$Arv))
cub <- data.frame(arvore = integer(0), dap = numeric(0), ht = numeric(0), v_real = numeric(0))

for (arv in arvores_cub) {
  sub <- dados_cub[dados_cub$Arv == arv, ]
  sub <- sub[order(sub$hi), ]
  v_real <- vol_smalian(sub$hi, sub$di)
  cub <- rbind(cub, data.frame(arvore = arv, dap = sub$DAP[1], ht = sub$HT[1], v_real = v_real))
}

cat("Calibration dataset built:", nrow(cub), "trees\n")
cat("DAP range:", min(cub$dap), "-", max(cub$dap), "cm |",
    "HT range:", min(cub$ht), "-", max(cub$ht), "m\n\n")

# -----------------------------------------------------------------------
# 2. Fit the single-entry and double-entry equations
# -----------------------------------------------------------------------
cat("=== Fitting volume equations ===\n")

modelo_se <- ajustar_simples_entrada(cub$dap, cub$v_real)
pred_se <- prever_simples_entrada(cub$dap, modelo_se)
aval_se <- avaliar_modelo(cub$v_real, pred_se)
cat(sprintf("Single-entry:      V = %.6f + %.8f*DAP^2 | R2=%.4f, RMSE=%.5f\n",
            modelo_se$b0, modelo_se$b1, aval_se$r2, aval_se$rmse))

modelo_spurr <- ajustar_spurr(cub$dap, cub$ht, cub$v_real)
pred_spurr <- prever_spurr(cub$dap, cub$ht, modelo_spurr)
aval_spurr <- avaliar_modelo(cub$v_real, pred_spurr)
cat(sprintf("Spurr:             V = %.6f + %.8f*(DAP^2*HT) | R2=%.4f, RMSE=%.5f\n",
            modelo_spurr$b0, modelo_spurr$b1, aval_spurr$r2, aval_spurr$rmse))

modelo_sh <- ajustar_schumacher_hall(cub$dap, cub$ht, cub$v_real)
pred_sh <- prever_schumacher_hall(cub$dap, cub$ht, modelo_sh)
aval_sh <- avaliar_modelo(cub$v_real, pred_sh)
cat(sprintf("Schumacher-Hall:   ln(V) = %.6f + %.6f*ln(DAP) + %.6f*ln(HT) | R2=%.4f, RMSE=%.5f\n",
            modelo_sh$b0, modelo_sh$b1, modelo_sh$b2, aval_sh$r2, aval_sh$rmse))

# -----------------------------------------------------------------------
# 3. Train and validate the ANN (leave-one-out cross-validation)
# -----------------------------------------------------------------------
#
# ARCHITECTURE CHOSEN (documented in the README):
#   1 hidden layer, 3 neurons, logistic (sigmoid) activation, linear output.
#   Kept deliberately simple given the small sample (36 trees), to reduce
#   overfitting risk, per the assignment's guidance.
#
# Inputs (DAP, HT) and output (volume) are standardized (mean 0, sd 1)
# before training -- required because DAP (~5-20 cm) and HT (~15-30 m) sit
# on very different numeric scales, which can destabilize training and
# unfairly weight the variable with larger raw numbers.
# -----------------------------------------------------------------------

cat("\n=== Training ANN (1 hidden layer, 3 neurons) with Leave-One-Out CV ===\n")

n_cub <- nrow(cub)
preds_loo <- numeric(n_cub)

for (i in seq_len(n_cub)) {
  treino <- cub[-i, ]
  teste  <- cub[i, ]

  # Standardize using ONLY the training fold's mean/sd (avoids leaking
  # information from the left-out tree into the scaling itself)
  dap_mean <- mean(treino$dap); dap_sd <- sd(treino$dap)
  ht_mean  <- mean(treino$ht);  ht_sd  <- sd(treino$ht)
  v_mean   <- mean(treino$v_real); v_sd <- sd(treino$v_real)

  X_treino <- cbind(
    dap = (treino$dap - dap_mean) / dap_sd,
    ht  = (treino$ht - ht_mean) / ht_sd
  )
  y_treino <- (treino$v_real - v_mean) / v_sd

  modelo_rna_loo <- nnet(
    x = X_treino, y = y_treino,
    size = 3, linout = TRUE, trace = FALSE, maxit = 500
  )

  X_teste <- cbind(
    dap = (teste$dap - dap_mean) / dap_sd,
    ht  = (teste$ht - ht_mean) / ht_sd
  )
  pred_padronizada <- predict(modelo_rna_loo, X_teste)
  preds_loo[i] <- pred_padronizada * v_sd + v_mean
}

aval_rna_loo <- avaliar_modelo(cub$v_real, preds_loo)
cat(sprintf("ANN (Leave-One-Out CV): R2=%.4f, RMSE=%.5f\n", aval_rna_loo$r2, aval_rna_loo$rmse))

# --- Also report the OPTIMISTIC in-sample performance, to make the
#     overfitting gap explicit (as the assignment asks to discuss) ---
dap_mean_full <- mean(cub$dap); dap_sd_full <- sd(cub$dap)
ht_mean_full  <- mean(cub$ht);  ht_sd_full  <- sd(cub$ht)
v_mean_full   <- mean(cub$v_real); v_sd_full <- sd(cub$v_real)

X_full <- cbind(
  dap = (cub$dap - dap_mean_full) / dap_sd_full,
  ht  = (cub$ht - ht_mean_full) / ht_sd_full
)
y_full <- (cub$v_real - v_mean_full) / v_sd_full

modelo_rna_final <- nnet(
  x = X_full, y = y_full,
  size = 3, linout = TRUE, trace = FALSE, maxit = 500
)

pred_full_padronizada <- predict(modelo_rna_final, X_full)
pred_full <- pred_full_padronizada * v_sd_full + v_mean_full
aval_rna_insample <- avaliar_modelo(cub$v_real, pred_full)

cat(sprintf("ANN (in-sample, OPTIMISTIC -- NOT how it should be reported): R2=%.4f, RMSE=%.5f\n",
            aval_rna_insample$r2, aval_rna_insample$rmse))
cat("--> The gap between in-sample and LOOCV performance reveals the overfitting risk.\n\n")

# -----------------------------------------------------------------------
# 4. Comparison summary and choice of best double-entry equation
# -----------------------------------------------------------------------
cat("=== Summary: all models compared (LOOCV used for the ANN) ===\n")
cat(sprintf("%-20s %10s %12s\n", "Model", "R2", "RMSE"))
cat(sprintf("%-20s %10.4f %12.5f\n", "Single-entry", aval_se$r2, aval_se$rmse))
cat(sprintf("%-20s %10.4f %12.5f\n", "Spurr", aval_spurr$r2, aval_spurr$rmse))
cat(sprintf("%-20s %10.4f %12.5f\n", "Schumacher-Hall", aval_sh$r2, aval_sh$rmse))
cat(sprintf("%-20s %10.4f %12.5f\n", "ANN (LOOCV)", aval_rna_loo$r2, aval_rna_loo$rmse))

# Chosen double-entry equation: Spurr (best R2/RMSE among double-entry
# regression options in this dataset -- see README for full justification)
cat("\nChosen double-entry equation for the volume table: SPURR\n")
cat("(best R2/RMSE among the double-entry regression equations; see README)\n\n")

# Save equations/metrics output (required deliverable)
equacoes_saida <- data.frame(
  modelo = c("simples_entrada", "spurr", "schumacher_hall", "rna_loocv"),
  b0 = c(modelo_se$b0, modelo_spurr$b0, modelo_sh$b0, NA),
  b1 = c(modelo_se$b1, modelo_spurr$b1, modelo_sh$b1, NA),
  b2 = c(NA, NA, modelo_sh$b2, NA),
  fator_correcao_log = c(NA, NA, modelo_sh$fator_correcao, NA),
  r2 = c(aval_se$r2, aval_spurr$r2, aval_sh$r2, aval_rna_loo$r2),
  rmse_m3 = c(aval_se$rmse, aval_spurr$rmse, aval_sh$rmse, aval_rna_loo$rmse)
)
write.csv(equacoes_saida, file.path(OUT_DIR, "equacoes_volume.csv"), row.names = FALSE)
cat("Saved:", file.path(OUT_DIR, "equacoes_volume.csv"), "\n\n")

# -----------------------------------------------------------------------
# 5. Build the double-entry volume table (DAP x Height matrix), using Spurr
# -----------------------------------------------------------------------
cat("=== Building double-entry volume table (Spurr equation) ===\n")

# Classes spanning the range observed in the 36 cubed trees
dap_classes <- seq(floor(min(cub$dap) / 2) * 2, ceiling(max(cub$dap) / 2) * 2, by = 2)
ht_classes  <- seq(floor(min(cub$ht) / 2) * 2, ceiling(max(cub$ht) / 2) * 2, by = 2)

tabela_volume <- matrix(NA, nrow = length(dap_classes), ncol = length(ht_classes))
rownames(tabela_volume) <- paste0("DAP_", dap_classes, "cm")
colnames(tabela_volume) <- paste0("HT_", ht_classes, "m")

for (i in seq_along(dap_classes)) {
  for (j in seq_along(ht_classes)) {
    tabela_volume[i, j] <- prever_spurr(dap_classes[i], ht_classes[j], modelo_spurr)
  }
}

tabela_df <- as.data.frame(tabela_volume)
tabela_df <- cbind(dap_classe_cm = dap_classes, tabela_df)
write.csv(tabela_df, file.path(OUT_DIR, "tabela_volume.csv"), row.names = FALSE)
cat("Saved:", file.path(OUT_DIR, "tabela_volume.csv"), "\n\n")

# -----------------------------------------------------------------------
# 6. Apply all three approaches to the full 215-tree inventory
# -----------------------------------------------------------------------
cat("=== Applying all three approaches to the full inventory ===\n")

cat("Loading inventory file:", INVENTARIO_FILE, "\n")
dados_inv <- read_excel(INVENTARIO_FILE)
dados_inv <- as.data.frame(dados_inv)
names(dados_inv)[names(dados_inv) == "PARCELA"] <- "plot"
names(dados_inv)[names(dados_inv) == "FILEIRA"] <- "row"
names(dados_inv)[names(dados_inv) == "ÁRVORE"] <- "tree"
names(dados_inv)[names(dados_inv) == "DAP"] <- "dbh"
names(dados_inv)[names(dados_inv) == "HT"] <- "ht"

required_cols <- c("plot", "row", "tree", "dbh", "ht")
missing_cols <- setdiff(required_cols, names(dados_inv))
if (length(missing_cols) > 0) {
  stop(paste0(
    "Expected column(s) not found in the inventory file: ",
    paste(missing_cols, collapse = ", "),
    ". Check that column names match PARCELA, FILEIRA, ARVORE, DAP, HT ",
    "(or edit the renaming lines above to match your file's actual names)."
  ))
}

dados_inv$ht_measured <- dados_inv$ht > 0

# --- Refit the hypsometric model (Challenge 02) using ONLY measured trees ---
medidas <- dados_inv[dados_inv$ht_measured, ]
modelo_hips <- ajustar_hipsometrico(medidas$dbh, medidas$ht)
cat(sprintf("Hypsometric model: ln(HT) = %.4f + %.4f*ln(DBH), correction factor = %.4f\n",
            modelo_hips$b0, modelo_hips$b1, modelo_hips$fator_correcao))

dados_inv$ht_final <- dados_inv$ht
mask_faltante <- !dados_inv$ht_measured
dados_inv$ht_final[mask_faltante] <- prever_altura_hipsometrica(
  dados_inv$dbh[mask_faltante], modelo_hips
)
cat("Heights estimated for", sum(mask_faltante), "of", nrow(dados_inv), "trees\n\n")

# --- Apply the three volume approaches ---
dados_inv$volume_simples_entrada_m3 <- prever_simples_entrada(dados_inv$dbh, modelo_se)
dados_inv$volume_dupla_entrada_m3   <- prever_spurr(dados_inv$dbh, dados_inv$ht_final, modelo_spurr)

X_inv <- cbind(
  dap = (dados_inv$dbh - dap_mean_full) / dap_sd_full,
  ht  = (dados_inv$ht_final - ht_mean_full) / ht_sd_full
)
pred_inv_padronizada <- predict(modelo_rna_final, X_inv)
dados_inv$volume_rna_m3 <- as.numeric(pred_inv_padronizada) * v_sd_full + v_mean_full

# --- Flag any negative volumes (sanity check -- linear single-entry model
#     can extrapolate below zero for very small DBH, outside the range of
#     the 36 cubed trees) ---
n_negativos <- sum(dados_inv$volume_simples_entrada_m3 < 0)
if (n_negativos > 0) {
  cat("WARNING:", n_negativos, "tree(s) got a NEGATIVE volume from the ",
      "single-entry equation -- almost certainly due to extrapolation below ",
      "the cubed sample's minimum DBH (", min(cub$dap), " cm). See README/report.\n", sep="")
}

# --- Stand totals ---
total_simples <- sum(dados_inv$volume_simples_entrada_m3)
total_dupla   <- sum(dados_inv$volume_dupla_entrada_m3)
total_rna     <- sum(dados_inv$volume_rna_m3)

cat("\n=== TOTAL STAND VOLUME (215 trees), by approach ===\n")
cat("Single-entry:          ", total_simples, "m3\n")
cat("Double-entry (Spurr):  ", total_dupla, "m3\n")
cat("ANN:                   ", total_rna, "m3\n")

# -----------------------------------------------------------------------
# Extrapolation risk diagnostic -- the most important limitation of this
# challenge. Checks how much of the inventory (by tree count AND by
# volume) falls outside the DAP/height range actually covered by the
# 36-tree calibration sample.
# -----------------------------------------------------------------------
dap_cal_min <- min(cub$dap); dap_cal_max <- max(cub$dap)
ht_cal_min  <- min(cub$ht);  ht_cal_max  <- max(cub$ht)

fora_da_amostra <- (dados_inv$dbh < dap_cal_min) | (dados_inv$dbh > dap_cal_max) |
  (dados_inv$ht_final < ht_cal_min) | (dados_inv$ht_final > ht_cal_max)

n_fora <- sum(fora_da_amostra)
v_fora <- sum(dados_inv$volume_dupla_entrada_m3[fora_da_amostra])

cat("\n=== EXTRAPOLATION RISK DIAGNOSTIC ===\n")
cat("Calibration sample range: DAP", dap_cal_min, "-", dap_cal_max, "cm | HT",
    ht_cal_min, "-", ht_cal_max, "m\n")
cat(sprintf("Trees OUTSIDE this range: %d of %d (%.1f%%)\n",
            n_fora, nrow(dados_inv), 100 * n_fora / nrow(dados_inv)))
cat(sprintf("Volume represented by those trees: %.2f of %.2f m3 (%.1f%%)\n",
            v_fora, total_dupla, 100 * v_fora / total_dupla))
cat(
  "\nWARNING: a large share of the stand's volume is being extrapolated\n",
  "beyond the calibration sample's range. All three approaches' estimates\n",
  "for the largest trees should be treated with caution. See the short\n",
  "report for the full discussion.\n",
  sep = ""
)

# --- Save final consolidated output (required deliverable) ---
output_cols <- c("plot", "row", "tree", "dbh", "ht_final", "ht_measured",
                  "volume_simples_entrada_m3", "volume_dupla_entrada_m3", "volume_rna_m3")
saida_final <- dados_inv[, output_cols]
names(saida_final)[names(saida_final) == "dbh"] <- "dap_cm"
names(saida_final)[names(saida_final) == "ht_final"] <- "altura_m"

write.csv(saida_final, file.path(OUT_DIR, "volume_povoamento.csv"), row.names = FALSE)
cat("\nSaved:", file.path(OUT_DIR, "volume_povoamento.csv"), "\n")

cat("\nPART B FINISHED.\n")
