# =============================================================================
# 01_parte_a_volume_reduzido.R
#
# DATA CHALLENGE 04 -- PART A
# Reduced log volume: Francon volume (Hoppus formula)
#
# Segments each of the 36 cubed trees into fixed-length commercial logs,
# calculates the geometric (Huber) and Francon (Hoppus) volume of each log,
# sums to a per-tree total, and compares against the real (Smalian) volume
# from Challenge 03.
#
# HOW TO USE:
#   1. Edit INPUT_FILE, OUT_DIR, and FUNCOES_FILE below.
#   2. Run: Rscript 01_parte_a_volume_reduzido.R
#
# Requires: readxl, writexl (install.packages(c("readxl","writexl")))
# =============================================================================

# =============================================================================
# CONFIG -- edit these three lines to match your computer
# =============================================================================
INPUT_FILE   <- "C:/path/to/your/cubagem.xlsx"          # <-- change this
OUT_DIR      <- "C:/path/to/your/outputs"                 # <-- change this
FUNCOES_FILE <- "C:/path/to/your/00_funcoes_desafio04.R" # <-- change this
# =============================================================================

if (!requireNamespace("readxl", quietly = TRUE)) install.packages("readxl")
if (!requireNamespace("writexl", quietly = TRUE)) install.packages("writexl")
library(readxl)
library(writexl)

if (!dir.exists(OUT_DIR)) dir.create(OUT_DIR, recursive = TRUE)
if (!file.exists(INPUT_FILE)) stop(paste0("File not found:\n", INPUT_FILE))
if (!file.exists(FUNCOES_FILE)) stop(paste0("File not found:\n", FUNCOES_FILE))

source(FUNCOES_FILE)

cat("Loading input file:", INPUT_FILE, "\n")
dados <- read_excel(INPUT_FILE)
names(dados)[names(dados) == "Talhão"] <- "Talhao"

cat("Dataset loaded:", nrow(dados), "rows,", length(unique(dados$Arv)), "trees\n\n")

# -----------------------------------------------------------------------
# PARAMETERS (documented and justified in the README)
# -----------------------------------------------------------------------
ALTURA_INICIAL <- 0.30   # meters -- disregards the stump (0 to 0.30 m)
COMPRIMENTO_TORA <- 2.0  # meters -- standard commercial log length

cat("Log segmentation parameters: initial height =", ALTURA_INICIAL,
    "m, log length =", COMPRIMENTO_TORA, "m\n\n")

# -----------------------------------------------------------------------
# Apply segmentation and volume calculations to every tree
# -----------------------------------------------------------------------
arvores <- sort(unique(dados$Arv))

resultados <- data.frame(
  arvore = integer(0),
  dap_cm = numeric(0),
  altura_m = numeric(0),
  n_toras = integer(0),
  volume_real_m3 = numeric(0),
  volume_geometrico_m3 = numeric(0),
  volume_francon_m3 = numeric(0)
)

for (arv in arvores) {
  sub <- dados[dados$Arv == arv, ]
  sub <- sub[order(sub$hi), ]

  hi <- sub$hi
  di <- sub$di
  dap <- sub$DAP[1]
  ht  <- sub$HT[1]

  # Real volume (Smalian), for reference -- reused from Challenge 03
  v_real <- vol_smalian(hi, di)

  # Segment into logs and calculate geometric + Francon volume per log
  toras <- segmentar_toras(hi, di, ht, ALTURA_INICIAL, COMPRIMENTO_TORA)

  v_geometrico <- sum(volume_geometrico_tora(toras$d_meio, toras$L))
  v_francon    <- sum(volume_francon_tora(toras$d_meio, toras$L))

  resultados <- rbind(resultados, data.frame(
    arvore = arv,
    dap_cm = dap,
    altura_m = ht,
    n_toras = nrow(toras),
    volume_real_m3 = v_real,
    volume_geometrico_m3 = v_geometrico,
    volume_francon_m3 = v_francon
  ))
}

# -----------------------------------------------------------------------
# Ratios required by the assignment
# -----------------------------------------------------------------------
resultados$razao_francon_geometrico <- resultados$volume_francon_m3 / resultados$volume_geometrico_m3
resultados$razao_francon_real       <- resultados$volume_francon_m3 / resultados$volume_real_m3

cat("=== Ratio: Francon / Geometric (should be essentially constant at pi/4 = 0.7854) ===\n")
print(summary(resultados$razao_francon_geometrico))

cat("\n=== Ratio: Francon / Real (Smalian) -- the practically meaningful comparison ===\n")
print(summary(resultados$razao_francon_real))

cat("\n=== Stand totals ===\n")
cat("Total real (Smalian):     ", sum(resultados$volume_real_m3), "m3\n")
cat("Total geometric (Part A): ", sum(resultados$volume_geometrico_m3), "m3\n")
cat("Total Francon:            ", sum(resultados$volume_francon_m3), "m3\n")

cat(
  "\nNOTE: the Francon/Geometric ratio should come out essentially IDENTICAL\n",
  "to pi/4 (0.7854) for every tree -- this is a pure mathematical identity,\n",
  "not something that varies with real data. If your ratio differs\n",
  "meaningfully from 0.7854, that indicates a bug, not a research finding.\n",
  "The Francon/Real ratio, in contrast, DOES vary meaningfully between trees\n",
  "-- that variation is the genuinely interesting result to discuss (see\n",
  "the short report).\n",
  sep = ""
)

# -----------------------------------------------------------------------
# Save output (required deliverable)
# -----------------------------------------------------------------------
output_path <- file.path(OUT_DIR, "volume_reduzido_toras.csv")
write.csv(resultados, output_path, row.names = FALSE)
cat("\nOutput saved to:", output_path, "\n")

cat("\nPART A FINISHED.\n")
