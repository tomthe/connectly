# =============================================================================
# Exercise: de-bias a digital-trace dataset
# =============================================================================
#
# We scraped the (fictional) academic social network "AcademiNet":
#   * the number of researcher profiles per country of affiliation and sex, and
#   * the number of profiles whose affiliation moved from one country to another in 2022.
# Such data are cheap, fast and available for almost every country -- so researchers are
# tempted to use them to count researchers and to measure scholarly migration.
#
# For some countries we know the TRUE numbers (from an official source). AcademiNet is
# not the research population: the scraped numbers are biased.
#
# YOUR TASK:
#   A. estimate the true number of researchers (`true_count`) for EVERY country and sex,
#   B. estimate the true number of moves (`true_moves`) for EVERY corridor in the list --
#      also where we have no validation data.
#
# Files (data/students/):
#   academinet_profiles.csv      iso3, country, sex, profiles     -- scraped, 150 countries x 2 sexes
#   academinet_moves.csv         from, to, moves                   -- scraped, 2022, both sexes
#   covariates.csv               region, income group, capital lat/lon, OECD membership,
#                                total population, internet users (%), GDP per capita (PPP),
#                                urban population (%), life expectancy, tertiary enrolment (%),
#                                R&D expenditure (% of GDP), researchers in R&D per million
#                                (UNESCO; another official statistic, incomplete)
#   validation_round1.csv        iso3, country, sex, true_count   -- a few countries
#   validation_moves_round1.csv  from, to, true_moves             -- all corridors from or to them
#   validation_*round2.csv       handed out later
#
# Like every bias: some of it is systematic (can be modelled), some of it is noise (cannot).

library(tidyverse)

DATA <- "data/students"    # adjust to where you saved the files
SEX_COLORS <- c(female = "#eb6834", male = "#2a78d6")
theme_set(theme_minimal())

profiles <- read_csv(file.path(DATA, "academinet_profiles.csv"))
moves <- read_csv(file.path(DATA, "academinet_moves.csv"))
cov <- read_csv(file.path(DATA, "covariates.csv"))
val1 <- read_csv(file.path(DATA, "validation_round1.csv"))
valm1 <- read_csv(file.path(DATA, "validation_moves_round1.csv"))

d <- profiles |> left_join(cov, by = c("iso3", "country"))
d


# ---- 1. The data ------------------------------------------------------------

ggplot(d, aes(gdp_pc_ppp, profiles / pop_total * 1e6, colour = sex)) +
  geom_point(alpha = 0.8) +
  scale_x_log10() + scale_y_log10() +
  scale_colour_manual(values = SEX_COLORS) +
  labs(x = "GDP per capita PPP", y = "profiles per million inhabitants")

moves |> arrange(desc(moves))


# ---- 2. The data against the validation set ---------------------------------

d |>
  inner_join(select(val1, iso3, sex, true_count), by = c("iso3", "sex")) |>
  ggplot(aes(true_count, profiles, colour = sex)) +
  geom_abline(linetype = "dashed", colour = "grey60") +
  geom_point(size = 2) +
  scale_x_log10() + scale_y_log10() +
  scale_colour_manual(values = SEX_COLORS) +
  labs(x = "validation: true number of researchers", y = "AcademiNet profiles")

moves |>
  inner_join(valm1, by = c("from", "to")) |>
  ggplot(aes(true_moves, moves + 0.5)) +
  geom_abline(linetype = "dashed", colour = "grey60") +
  geom_point(alpha = 0.5) +
  scale_x_log10() + scale_y_log10() +
  labs(x = "validation: true moves", y = "AcademiNet moves + 0.5")


# ---- 3. Discussion (10 min, in pairs) ---------------------------------------
# * Can we make use of this dataset at all? For what?
# * Which biases do you expect a priori? Which can you already SEE -- without the
#   validation data?
# * What does the validation set tell you -- and what can it NOT tell you?
#   Look at WHICH countries it contains. And which countries the validated corridors reach.


# ---- 4. Task ----------------------------------------------------------------
# De-bias the dataset as well as possible, so that it matches the true counts --
# not only where we have validation data, but everywhere.
#
# * The scoring function below reports the mean LOG error (0.1 ~ 10% off).
# * Careful: a good score on the validation countries does not mean a good estimate elsewhere.
# * Hand in two CSVs:
#     researchers: iso3, country, sex, estimate   (300 rows)
#     moves:       from, to, estimate             (all corridors in academinet_moves.csv)
#   Optional: lo90, hi90 (a 90% interval). The instructor scores them against the full truth.

score <- function(est, truth) {
  e <- log(est / truth)
  tibble(n = length(e), bias = mean(e), MALE = mean(abs(e)), RMSLE = sqrt(mean(e^2)))
}

# baseline A: take the scraped numbers at face value
baseline <- d |> transmute(iso3, country, sex, estimate = profiles)
baseline |> inner_join(val1, by = c("iso3", "country", "sex")) |> with(score(estimate, true_count))

# baseline B (moves of 0 cannot be scored on the log scale: use at least 0.5)
baseline_m <- moves |> transmute(from, to, estimate = pmax(moves, 0.5))
baseline_m |> inner_join(valm1, by = c("from", "to")) |> with(score(estimate, true_moves))

# --- your de-biasing here ---
my_estimate <- baseline
my_estimate_m <- baseline_m

# write_csv(select(my_estimate, iso3, country, sex, estimate), "researchers_<your_name>.csv")
# write_csv(select(my_estimate_m, from, to, estimate), "moves_<your_name>.csv")


# ---- 5. Round 2 -------------------------------------------------------------
# Load validation_round2.csv (~35 countries from all regions) and
# validation_moves_round2.csv and revisit your models.
# Did they hold up? Which choices did you have to change?
# Use leave-one-COUNTRY-out cross-validation to compare models.

# val2 <- read_csv(file.path(DATA, "validation_round2.csv"))
# valm2 <- read_csv(file.path(DATA, "validation_moves_round2.csv"))


#
#
#
#
#
#
#
#
#
#
# ---- Hints: read one at a time, only when stuck -----------------------------
#
#
#
#
#
#
#
#
#
#
#
# Hint 1 -- where to look
#   Plot things WITHOUT the validation data first: profiles relative to the UNESCO
#   researcher numbers against each covariate; the female share of profiles; the
#   distribution of the scraped numbers themselves. Round numbers? Identical values?
#
#
#
#
#
#
# Hint 2 -- scale
#   The bias is mostly multiplicative. Work with log(profiles / true_count) -- the log
#   "coverage" of the platform. Is the relationship a straight line everywhere?
#
#
#
#
#
#
# Hint 3 -- which covariate?
#   What makes researchers create a profile on an academic network? Is the effect the
#   same for women and men? Some covariates have missing values -- can you fill them in
#   from similar countries?
#
#
#
#
#
#
# Hint 4 -- outliers
#   Some countries do not fit any smooth pattern. Should they be used to fit your
#   correction? What estimate could you give them instead? What does "10" really mean?
#
#
#
#
#
#
# Hint 5 -- the validation set
#   Round 1 contains only OECD countries. What range of GDP does it cover?
#   The validated corridors, however, connect these countries with ALL kinds of countries.
#   If a move is only visible when the researcher is visible in both countries, what
#   do the corridors tell you about the coverage of the partner country?
#
#
#
#
#
#
# Hint 6 -- moves
#   Many corridors have only a handful of scraped moves, some none at all. Dividing by
#   the coverage amplifies that noise. Migration flows are often reciprocal: does the
#   corridor in the opposite direction help? Could you combine two estimates?
