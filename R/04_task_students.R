# =============================================================================
# Exercise: de-bias a digital-trace dataset
# =============================================================================
#
# We scraped the (fictional) social network "Connectly" and counted the user profiles
# per country and sex. Such data are cheap, fast and available for almost every
# country -- so researchers are tempted to use them as a proxy for population counts.
#
# For some countries we know the TRUE number of people in the group these users
# belong to (`true_count`, from an official source). Connectly users are not that group:
# the scraped numbers are biased.
#
# YOUR TASK: turn the scraped numbers into the best possible estimate of `true_count`
# for EVERY country and sex -- also where we have no validation data.
#
# Files (data/students/):
#   connectly_users.csv     iso3, country, sex, users      -- scraped, 217 countries x 2 sexes
#   covariates.csv          region, income group, capital lat/lon, OECD membership,
#                           total population, internet users (%), GDP per capita (PPP),
#                           urban population (%), life expectancy, tertiary enrolment (%)
#   validation_round1.csv   iso3, country, sex, true_count -- a few countries
#   validation_round2.csv   handed out later
#
# Like every bias: some of it is systematic (can be modelled), some of it is noise (cannot).

library(tidyverse)

DATA <- "data/students"    # adjust to where you saved the files
SEX_COLORS <- c(female = "#eb6834", male = "#2a78d6")
theme_set(theme_minimal())

users <- read_csv(file.path(DATA, "connectly_users.csv"))
cov <- read_csv(file.path(DATA, "covariates.csv"))
val1 <- read_csv(file.path(DATA, "validation_round1.csv"))

d <- users |> left_join(cov, by = c("iso3", "country"))
d


# ---- 1. The data ------------------------------------------------------------

ggplot(d, aes(internet_pct, users / pop_total, colour = sex)) +
  geom_point(alpha = 0.8) +
  scale_y_log10() +
  scale_colour_manual(values = SEX_COLORS) +
  labs(x = "internet users (% of population)", y = "users / total population")


# ---- 2. The data against the validation set ---------------------------------

d |>
  inner_join(select(val1, iso3, sex, true_count), by = c("iso3", "sex")) |>
  ggplot(aes(true_count, users, colour = sex)) +
  geom_abline(linetype = "dashed", colour = "grey60") +
  geom_point(size = 2) +
  scale_x_log10() + scale_y_log10() +
  scale_colour_manual(values = SEX_COLORS) +
  labs(x = "validation: true count", y = "Connectly users")


# ---- 3. Discussion (10 min, in pairs) ---------------------------------------
# * Can we make use of this dataset at all? For what?
# * Which biases do you expect a priori? Which can you already SEE -- without the
#   validation data?
# * What does the validation set tell you -- and what can it NOT tell you?
#   Look at WHICH countries it contains.


# ---- 4. Task ----------------------------------------------------------------
# De-bias the dataset as well as possible, so that it matches the true counts --
# not only where we have validation data, but everywhere.
#
# * The scoring function below reports the mean LOG error (0.1 ~ 10% off).
# * Careful: a good score on the validation countries does not mean a good estimate elsewhere.
# * Hand in a CSV with the columns iso3, country, sex, estimate (434 rows).
#   Optional: lo90, hi90 (a 90% interval). The instructor scores it against the full truth.

score <- function(est_df, val) {
  est_df |>
    inner_join(select(val, iso3, sex, true_count), by = c("iso3", "sex")) |>
    summarise(n = n(),
              bias = mean(log(estimate / true_count)),
              MALE = mean(abs(log(estimate / true_count))),
              RMSLE = sqrt(mean(log(estimate / true_count)^2)))
}

# baseline: take the scraped numbers at face value
baseline <- d |> transmute(iso3, country, sex, estimate = users)
score(baseline, val1)

# --- your de-biasing here ---
my_estimate <- baseline

score(my_estimate, val1)
# write_csv(select(my_estimate, iso3, country, sex, estimate), "submission_<your_name>.csv")


# ---- 5. Round 2 -------------------------------------------------------------
# Load validation_round2.csv (~50 countries from all regions) and revisit your model.
# Did it hold up? Which choices did you have to change?
# Use leave-one-COUNTRY-out cross-validation to compare models.

# val2 <- read_csv(file.path(DATA, "validation_round2.csv"))
# score(my_estimate, val2)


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
#   Plot things WITHOUT the validation data first: users per total population against
#   each covariate; the female/male ratio of users; the distribution of the scraped
#   numbers themselves. Round numbers? Suspiciously identical values?
#
#
#
#
#
#
# Hint 2 -- scale
#   The bias is mostly multiplicative. Work with log(users / true_count) -- the log
#   "coverage" of the platform.
#
#
#
#
#
#
# Hint 3 -- which covariate?
#   What do you need in order to use a social network? Is the effect the same for
#   women and men? Some covariates have missing values -- can you fill them in from
#   similar countries?
#
#
#
#
#
#
# Hint 4 -- outliers
#   Some countries do not fit any smooth pattern. Should they be used to fit your
#   correction? What estimate could you give them instead?
#
#
#
#
#
#
# Hint 5 -- the validation set
#   Round 1 contains only OECD countries. What range of internet use does it cover?
#   What happens when you apply a fitted line far outside that range? Is there a
#   reasonable assumption that reduces what you have to estimate?
#
#
#
#
#
#
# Hint 6 -- another source
#   You know the total population of every country. Could you estimate true_count
#   WITHOUT Connectly (what share of the population is it)? Could you combine both estimates?
