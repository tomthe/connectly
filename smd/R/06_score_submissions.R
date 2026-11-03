# Score student submissions against the full ground truth.
#
# usage (from the smd/ project root):
#   Rscript R/06_score_submissions.R medium submissions/*.csv
# Researcher files need iso3, sex, estimate; move files need from, to, estimate
# (both optionally lo90, hi90). The type is recognised from the columns.
# Prints one leaderboard per type, for all rows and for rows outside the round-2 validation set.

library(tidyverse)

args <- commandArgs(trailingOnly = TRUE)
variant <- args[1]
files <- args[-1]

ins <- file.path("data", variant, "instructor")
truth <- read_csv(file.path(ins, "ground_truth_and_bias.csv"), show_col_types = FALSE) |>
  select(iso3, sex, true = true_count)
truth_m <- read_csv(file.path(ins, "ground_truth_moves.csv"), show_col_types = FALSE) |>
  select(from, to, true = true_moves)
val2 <- read_csv(file.path("data", variant, "students", "validation_round2.csv"), show_col_types = FALSE)

score <- function(path) {
  sub <- read_csv(path, show_col_types = FALSE)
  if (all(c("from", "to") %in% names(sub))) {
    type <- "moves"
    m <- truth_m |> left_join(sub, by = c("from", "to")) |>
      mutate(oos = !(from %in% val2$iso3 | to %in% val2$iso3))
  } else {
    type <- "researchers"
    m <- truth |> left_join(sub, by = c("iso3", "sex")) |>
      mutate(oos = !iso3 %in% val2$iso3)
  }
  m <- m |> mutate(e = log(estimate / true))
  out <- tibble(
    type,
    submission = tools::file_path_sans_ext(basename(path)),
    missing_rows = sum(is.na(m$e)),
    MALE_all = mean(abs(m$e), na.rm = TRUE),
    RMSLE_all = sqrt(mean(m$e^2, na.rm = TRUE)),
    MALE_out_of_sample = mean(abs(m$e[m$oos]), na.rm = TRUE),
    bias_all = mean(m$e, na.rm = TRUE)
  )
  if (all(c("lo90", "hi90") %in% names(m))) {
    out$coverage90 <- mean(m$true >= m$lo90 & m$true <= m$hi90, na.rm = TRUE)
  }
  out
}

map(files, score) |>
  list_rbind() |>
  arrange(type, MALE_all) |>
  mutate(across(where(is.double), \(x) round(x, 3))) |>
  split(~type) |>
  walk(\(x) print(select(x, -type), width = Inf))
