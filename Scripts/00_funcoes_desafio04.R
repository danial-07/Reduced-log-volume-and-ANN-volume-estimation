# =============================================================================
# 00_funcoes_desafio04.R
#
# Shared functions for Data Challenge 04 (Reduced Log Volume and Volume Table).
# Sourced by both 01_parte_a_volume_reduzido.R and 02_parte_b_equacoes_e_rna.R.
#
# Includes functions REUSED from earlier challenges (documented as such) plus
# NEW functions specific to Challenge 04.
# =============================================================================

# -----------------------------------------------------------------------
# REUSED FROM CHALLENGE 03 (00_funcoes.R)
# -----------------------------------------------------------------------

area_seccional <- function(d_cm) {
  (pi / 4) * (d_cm / 100)^2
}

diametro_interpolado <- function(hi, di, altura_alvo) {
  ord <- order(hi)
  hi <- hi[ord]; di <- di[ord]
  n <- length(hi)

  if (altura_alvo <= hi[1]) return(di[1])
  if (altura_alvo >= hi[n]) return(di[n])

  idx_lower <- max(which(hi <= altura_alvo))
  idx_upper <- min(which(hi >= altura_alvo))
  h0 <- hi[idx_lower]; h1 <- hi[idx_upper]
  d0 <- di[idx_lower]; d1 <- di[idx_upper]

  if (h1 == h0) return(d0)
  d0 + (d1 - d0) * (altura_alvo - h0) / (h1 - h0)
}

vol_smalian <- function(hi, di) {
  ord <- order(hi)
  hi <- hi[ord]; di <- di[ord]
  n <- length(hi)

  if (n < 2) {
    stop(paste0("vol_smalian() requires at least 2 measured points; got n = ", n))
  }

  v <- area_seccional(di[1]) * hi[1]  # ground segment (cylinder), as in Challenge 03

  for (i in seq_len(n - 1)) {
    A0 <- area_seccional(di[i])
    A1 <- area_seccional(di[i + 1])
    L  <- hi[i + 1] - hi[i]
    v <- v + ((A0 + A1) / 2) * L
  }

  v
}

# -----------------------------------------------------------------------
# REUSED FROM CHALLENGE 02 (hypsometric relationship)
# -----------------------------------------------------------------------
#
# ajustar_hipsometrico(dbh_medido, ht_medido)
#   Fits the log-log hypsometric model ln(HT) = b0 + b1*ln(DBH) on trees with
#   MEASURED height, and returns the coefficients plus the Baskerville
#   back-transformation correction factor (needed because a naive exp()
#   back-transform from log scale systematically underestimates the mean).
#
# prever_altura_hipsometrica(dbh_novo, modelo)
#   Applies a fitted model (from ajustar_hipsometrico) to predict height for
#   new trees, given their DBH.
# -----------------------------------------------------------------------

ajustar_hipsometrico <- function(dbh_medido, ht_medido) {
  ln_dbh <- log(dbh_medido)
  ln_ht  <- log(ht_medido)

  fit <- lm(ln_ht ~ ln_dbh)
  b0 <- coef(fit)[1]
  b1 <- coef(fit)[2]

  n <- length(ln_ht)
  see_log <- sqrt(sum(resid(fit)^2) / (n - 2))
  fator_correcao <- exp((see_log^2) / 2)

  list(b0 = b0, b1 = b1, fator_correcao = fator_correcao)
}

prever_altura_hipsometrica <- function(dbh_novo, modelo) {
  modelo$fator_correcao * exp(modelo$b0 + modelo$b1 * log(dbh_novo))
}

# -----------------------------------------------------------------------
# NEW FOR CHALLENGE 04 -- PART A: log segmentation and reduced volumes
# -----------------------------------------------------------------------
#
# segmentar_toras(hi, di, ht, altura_inicial, comprimento)
#
# STRATEGY ADOPTED (documented here and in the README):
#   - altura_inicial = 0.30 m: the stump (0 to 0.30 m) is excluded from the
#     commercial log volume, since it is not harvested as merchantable wood
#     -- this is a deliberate, different choice from Challenge 03, where the
#     ground segment WAS included in the tree's total real volume. This
#     means Part A's totals are expected to be somewhat lower than
#     Challenge 03's Smalian total for this reason ALONE, before any
#     Francon reduction is even applied.
#   - comprimento = 2.0 m: a standard commercial sawlog length.
#   - The LAST log at the top of the stem is allowed to be SHORTER than
#     2.0 m (rather than being discarded), so that no real volume is
#     silently thrown away -- consistent with the same "don't discard
#     small real segments" philosophy used for the ground segment in
#     Challenge 03.
#
# Returns a data frame with one row per log: h_inicio, h_fim, d_meio, L.
# -----------------------------------------------------------------------

segmentar_toras <- function(hi, di, ht, altura_inicial = 0.30, comprimento = 2.0) {
  h_inicio_vec <- c()
  h_fim_vec <- c()
  d_meio_vec <- c()
  L_vec <- c()

  h_atual <- altura_inicial
  while (h_atual < ht) {
    h_fim <- min(h_atual + comprimento, ht)
    L <- h_fim - h_atual
    if (L <= 1e-6) break

    h_meio <- (h_atual + h_fim) / 2
    d_meio <- diametro_interpolado(hi, di, h_meio)

    h_inicio_vec <- c(h_inicio_vec, h_atual)
    h_fim_vec <- c(h_fim_vec, h_fim)
    d_meio_vec <- c(d_meio_vec, d_meio)
    L_vec <- c(L_vec, L)

    h_atual <- h_fim
  }

  data.frame(h_inicio = h_inicio_vec, h_fim = h_fim_vec, d_meio = d_meio_vec, L = L_vec)
}

# -----------------------------------------------------------------------
# volume_geometrico_tora(d_meio_cm, L_m)
#   Huber cylinder volume of one log, using its midpoint diameter.
# -----------------------------------------------------------------------
volume_geometrico_tora <- function(d_meio_cm, L_m) {
  area_seccional(d_meio_cm) * L_m
}

# -----------------------------------------------------------------------
# volume_francon_tora(d_meio_cm, L_m)
#   Francon (Hoppus) volume of one log.
#
# IMPORTANT -- FORMULA CORRECTION (documented in full in the README):
#   The assignment PDF's reference table states this formula as
#   "V = (C/40.000)^2 * L", which is a units error (verified algebraically:
#   this literal formula produces a Francon/Geometric ratio of
#   0.0000785, not the stated theoretical constant pi/4 = 0.7854 -- off by
#   a factor of exactly 10,000). The corrected formula, verified to
#   reproduce the theoretical pi/4 ratio EXACTLY against the geometric
#   (Huber) volume above, is:
#
#     V_Francon (m3) = ((C_cm / 4)^2 / 10,000) * L_m,  with C_cm = pi * d_meio_cm
#
#   Equivalently, as a single constant: V_Francon = (pi^2 / 160,000) * d_meio_cm^2 * L_m
# -----------------------------------------------------------------------
volume_francon_tora <- function(d_meio_cm, L_m) {
  C_cm <- pi * d_meio_cm
  ((C_cm / 4)^2 / 10000) * L_m
}

# -----------------------------------------------------------------------
# NEW FOR CHALLENGE 04 -- PART B: volume equations
# -----------------------------------------------------------------------

# --- Single-entry: V = b0 + b1*DAP^2 ---
ajustar_simples_entrada <- function(dap, volume_real) {
  fit <- lm(volume_real ~ I(dap^2))
  list(b0 = coef(fit)[1], b1 = coef(fit)[2], fit = fit)
}

prever_simples_entrada <- function(dap, modelo) {
  modelo$b0 + modelo$b1 * (dap^2)
}

# --- Double-entry (Spurr): V = b0 + b1*(DAP^2 * HT) ---
ajustar_spurr <- function(dap, ht, volume_real) {
  x <- (dap^2) * ht
  fit <- lm(volume_real ~ x)
  list(b0 = coef(fit)[1], b1 = coef(fit)[2], fit = fit)
}

prever_spurr <- function(dap, ht, modelo) {
  modelo$b0 + modelo$b1 * (dap^2 * ht)
}

# --- Double-entry (Schumacher-Hall): ln(V) = b0 + b1*ln(DAP) + b2*ln(HT) ---
ajustar_schumacher_hall <- function(dap, ht, volume_real) {
  ln_v <- log(volume_real)
  ln_d <- log(dap)
  ln_h <- log(ht)
  fit <- lm(ln_v ~ ln_d + ln_h)

  n <- length(ln_v)
  see_log <- sqrt(sum(resid(fit)^2) / (n - 3))
  fator_correcao <- exp((see_log^2) / 2)

  list(b0 = coef(fit)[1], b1 = coef(fit)[2], b2 = coef(fit)[3],
       fator_correcao = fator_correcao, fit = fit)
}

prever_schumacher_hall <- function(dap, ht, modelo) {
  modelo$fator_correcao * exp(modelo$b0 + modelo$b1 * log(dap) + modelo$b2 * log(ht))
}

# -----------------------------------------------------------------------
# Model evaluation helper -- R^2 and RMSE given real and predicted values
# -----------------------------------------------------------------------
avaliar_modelo <- function(real, previsto) {
  resid <- real - previsto
  ss_res <- sum(resid^2)
  ss_tot <- sum((real - mean(real))^2)
  r2 <- 1 - ss_res / ss_tot
  rmse <- sqrt(mean(resid^2))
  list(r2 = r2, rmse = rmse, residuos = resid)
}
