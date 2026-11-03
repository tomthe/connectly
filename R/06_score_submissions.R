# Score student submissions against the full ground truth.
#
# usage (from the project root):
#   Rscript R/06_score_submissions.R medium submissions/*.csv
# Each CSV needs iso3, sex, estimate (optional lo90, hi90).
# Prints a leaderboard for all countries and for countries outside the round-2 validation set.

library(tidyverse)

args <- commandArgs(trailingOnly = TRUE)
variant <- args[1]
files <- args[-1]

truth <- read_csv(file.path("data", variant, "instructor", "ground_truth_and_bias.csv"),
                  show_col_types = FALSE) |>
  select(iso3, sex, true_count)
val2 <- read_csv(file.path("data", variant, "students", "validation_round2.csv"), show_col_types = FALSE)

score <- function(path) {
  sub <- read_csv(path, show_col_types = FALSE)
  m <- truth |>
    left_join(sub, by = c("iso3", "sex")) |>
    mutate(e = log(estimate / true_count), oos = !iso3 %in% val2$iso3)
  out <- tibble(
    submission = tools::file_path_sans_ext(basename(path)),
    missing_rows = sum(is.na(m$e)),
    MALE_all = mean(abs(m$e), na.rm = TRUE),
    RMSLE_all = sqrt(mean(m$e^2, na.rm = TRUE)),
    MALE_out_of_sample = mean(abs(m$e[m$oos]), na.rm = TRUE),
    bias_all = mean(m$e, na.rm = TRUE)
  )
  if (all(c("lo90", "hi90") %in% names(m))) {
    out$coverage90 <- mean(m$true_count >= m$lo90 & m$true_count <= m$hi90, na.rm = TRUE)
  }
  out
}

map(files, score) |>
  list_rbind() |>
  arrange(MALE_all) |>
  mutate(across(where(is.double), \(x) round(x, 3))) |>
  print(width = Inf)
