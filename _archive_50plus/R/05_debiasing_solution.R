# =============================================================================
# De-biasing a digital-trace dataset: worked solution (instructor)
# =============================================================================
#
# Setting: we scraped the (fictional) social network "Connectly" and counted user
# profiles per country and sex (`users`). For some countries we know the true size of
# the group these users belong to (`true_count`, from an official source).
# Goal: estimate `true_count` for ALL countries, including those without validation data.
#
# This script goes through the steps a careful analyst might take, including dead ends.
# Section 6 (instructor only) compares everything with the full ground truth.
# Run from the project root (open debiasing.Rproj), section by section.
# The comments describe what you see in the "medium" variant.

library(tidyverse)
source("R/plot_theme.R")

VARIANT <- "medium"   # "easy", "medium" or "hard"
stu <- file.path("data", VARIANT, "students")
ins <- file.path("data", VARIANT, "instructor")

users <- read_csv(file.path(stu, "connectly_users.csv"), show_col_types = FALSE)
cov <- read_csv(file.path(stu, "covariates.csv"), show_col_types = FALSE)
val1 <- read_csv(file.path(stu, "validation_round1.csv"), show_col_types = FALSE)
val2 <- read_csv(file.path(stu, "validation_round2.csv"), show_col_types = FALSE)

d <- users |>
  left_join(cov, by = c("iso3", "country")) |>
  mutate(female = as.numeric(sex == "female"))


# ---- 0. How do we measure "good"? -------------------------------------------
# We work on the log scale: log(est / true) = 0.1 means ~10% too high.
# Log errors treat over- and underestimation symmetrically and do not let China
# and India dominate.
#   bias  = mean log error (systematic over/underestimation)
#   MALE  = mean absolute log error (~ typical % error)
#   RMSLE = root mean squared log error (punishes big misses)

truth_for <- function(val) {
  d |> select(iso3, sex) |> left_join(select(val, iso3, sex, true_count), by = c("iso3", "sex")) |> pull(true_count)
}

score <- function(est, val, method = "") {
  truth <- truth_for(val)
  e <- log(est / truth)[!is.na(truth)]
  tibble(method, n = length(e), bias = mean(e), MALE = mean(abs(e)), RMSLE = sqrt(mean(e^2)))
}

results <- list()    # collects every method's estimate for the final comparison
results[["0 raw users"]] <- d$users
score(d$users, val1, "raw users vs round 1")


# ---- 1. Look at the data before touching the validation set ----------------
# A lot can be learned without any ground truth. Total population is known for
# every country, so users / total population already shows systematic patterns.

d <- d |> mutate(users_per_pop = users / pop_total)

ggplot(d, aes(internet_pct, users_per_pop, colour = sex)) +
  geom_point(alpha = 0.8) +
  geom_text(data = filter(d, sex == "male", iso3 %in% c("CHN", "IRN", "TUV")),
            aes(label = country), hjust = -0.1, size = 3, colour = INK2) +
  scale_y_log10() +
  scale_colour_manual(values = SEX_COLORS) +
  labs(x = "internet users (%)", y = "users / total population", colour = NULL,
       title = "Users per capita rise steeply with internet use")

# What we see -- and what we suspect:
# 1. Internet use is a strong driver (you need internet to use a social network).
#    Roughly linear on the log scale -> a multiplicative bias.
# 2. Women are below men where internet use is low -> the bias differs by sex.
# 3. Outliers far below the cloud: China, Iran -- the platform is probably blocked there.
#    No smooth correction will fix these.
# 4. Outliers far above: tiny island states reporting exactly 1,000.
#    Looks like a display floor ("< 1,000 users"). Nauru's floor is larger than its true count!
# 5. Missing covariate values: internet use is unknown for a few countries.

d |> filter(users == 1000) |> distinct(country)
table(significant_digits = nchar(str_remove(as.character(d$users), "0+$")))  # rounded to 2 digits: ignorable
d |> filter(is.na(internet_pct)) |> distinct(country)
d |> filter(is.na(gdp_pc_ppp)) |> distinct(country)

# The sex ratio is informative too: in most populations women and men are roughly
# balanced, so ratios far below 1 hint at bias. (Exception: Gulf states, where many
# male labour migrants live -- there a low ratio is demography.)
users |>
  pivot_wider(names_from = sex, values_from = users) |>
  left_join(cov, by = c("iso3", "country")) |>
  ggplot(aes(internet_pct, female / male)) +
  geom_hline(yintercept = 1, colour = GREY, linetype = "dashed") +
  geom_point(colour = AQUA) +
  labs(x = "internet users (%)", y = "female / male users", title = "Gender gap among users")


# ---- 1b. Data preparation that needs no validation data --------------------
# * Impute missing internet use from similar countries (regression on GDP,
#   urbanisation, life expectancy, region), on the logit scale so predictions
#   stay within (0, 100%).
# * Flag anomalies with a robust regression of log(users / total pop) on internet,
#   sex and life expectancy (proxy for the population structure). Blocking a platform
#   affects a whole country, so we average the residuals of both sexes and look for
#   countries FAR BELOW expectation (robust z < -6; blocking means 10-100x fewer users).
#   Plus everything at the 1,000 floor. Flagged rows must not be used to *train*
#   a correction, and their estimates need another source.

imp <- cov |>
  mutate(logit_net = qlogis(pmin(pmax(internet_pct, 1), 99.5) / 100),
         log_gdp = log(gdp_pc_ppp),
         across(c(log_gdp, urban_pct, life_exp), \(x) replace_na(x, mean(x, na.rm = TRUE))))
imp_fit <- lm(logit_net ~ region + log_gdp + urban_pct + life_exp, data = imp)
summary(imp_fit)$r.squared
imp <- imp |> mutate(net = plogis(coalesce(logit_net, predict(imp_fit, imp))))
imp |> filter(is.na(internet_pct)) |> select(country, net)

d <- d |>
  left_join(select(imp, iso3, net), by = "iso3") |>
  mutate(log_net = log(net),
         fem_lognet = female * log_net,
         log_gdp = log(replace_na(gdp_pc_ppp, median(gdp_pc_ppp, na.rm = TRUE))),
         abs_lat = replace_na(abs(lat), median(abs(lat), na.rm = TRUE)))

robust <- MASS::rlm(log(users_per_pop) ~ log_net + fem_lognet + life_exp, data = d, maxit = 100)
res <- residuals(robust)
d <- d |>
  mutate(res = res) |>
  mutate(robust_z = (mean(res) - median(!!res)) / mad(!!res),   # country mean vs ALL residuals
         floored = any(users <= 1000), .by = iso3) |>
  mutate(anomaly = robust_z < -6 | floored)
d |> filter(abs(robust_z) > 3 | floored, sex == "female") |>
  select(country, internet_pct, robust_z, floored, anomaly) |>
  arrange(robust_z)

# Look at the list before trusting it:
# * China, Iran: far below expectation -> platform blocked (plausible).
# * Tiny island states: at the display floor (both sexes flagged, even if only one is at 1,000).
# * Gulf states (UAE, Qatar, Oman, Saudi Arabia) are borderline (z around -3 to -4) but NOT
#   flagged: most residents are young male labour migrants, so the target group is a small
#   share of the total population. That is demography, not platform bias. With a naive
#   threshold of |z| > 3.5 they would be false positives -- try it and see what happens
#   in the final evaluation.


# ---- 2. Round 1: ten OECD countries -----------------------------------------

d <- d |> mutate(truth_r1 = truth_for(val1), truth_r2 = truth_for(val2))
t1 <- d |> filter(!is.na(truth_r1)) |> mutate(y = log(users / truth_r1))   # y = log coverage

# 2a. One correction factor for everybody: assumes the same coverage everywhere,
#     which we already know is wrong.
exp(mean(t1$y))
results[["1 global factor (r1)"]] <- d$users / exp(mean(t1$y))

# 2b. Regress coverage on internet use: log(coverage) = a + b * log(net),
#     i.e. a power law coverage = e^a * net^b. Coverage -> 0 when internet -> 0,
#     and it matches the roughly linear pattern on the log scale.
m_r1 <- lm(y ~ log_net, data = t1)
coef(m_r1)
results[["2 internet regression (r1)"]] <- d$users / exp(predict(m_r1, d))
range(t1$internet_pct)   # internet range in round 1 ...
range(d$internet_pct, na.rm = TRUE)   # ... vs overall

# Problem: extrapolation. Round 1 only covers countries with high internet use.
# The slope is estimated from a tiny range, it is very uncertain, and we apply it
# to countries with 10% internet use -- far outside the data.

# 2c. Use prior knowledge instead of (only) data. A defensible assumption:
#     "Connectly users are a roughly constant fraction of internet users"
#     -> coverage proportional to net, i.e. fix b = 1 and only estimate the level.
m_r1_fixed <- lm(y ~ 1 + offset(log_net), data = t1)
results[["2c fixed slope b=1 (r1)"]] <- d$users / exp(predict(m_r1_fixed, d))

grid <- tibble(log_net = log(seq(0.05, 1, length.out = 100)))
bind_rows(
  grid |> mutate(model = sprintf("free slope (b = %.2f)", coef(m_r1)[2]), coverage = exp(predict(m_r1, grid))),
  grid |> mutate(model = "fixed slope (b = 1)", coverage = exp(predict(m_r1_fixed, grid)))
) |>
  ggplot(aes(exp(log_net), coverage)) +
  geom_line(aes(colour = model), linewidth = 0.9) +
  geom_point(data = t1, aes(y = exp(y)), colour = BLUE) +
  scale_y_log10() +
  scale_colour_manual(values = c(AQUA, ORANGE)) +
  labs(x = "internet share", y = "users / true count", colour = NULL,
       title = "Round 1: two models, same data, very different extrapolations")

map(names(results), \(k) score(results[[k]], val1, k)) |> list_rbind()

# Both lines fit the ten points about equally well -- the in-sample score cannot tell
# which one extrapolates better. Cross-validation only helps *within* the range of
# the validation data. A non-representative validation set cannot speak about where
# it has no observations: we need assumptions or more (diverse) validation data.
# Discussion: which of the two would you report? How would you communicate uncertainty?


# ---- 3. Round 2: ~50 countries from all regions -----------------------------

t2 <- d |> filter(!is.na(truth_r2)) |> mutate(y = log(users / truth_r2))

t2 |>
  mutate(log10_gdp = log10(gdp_pc_ppp), log10_pop = log10(pop_total)) |>
  pivot_longer(c(internet_pct, log10_gdp, urban_pct, life_exp, abs_lat, log10_pop),
               names_to = "covariate", values_to = "x") |>
  ggplot(aes(x, y)) +
  geom_point(aes(colour = sex), alpha = 0.8) +
  geom_point(data = \(df) filter(df, anomaly), shape = 1, size = 3.5) +
  facet_wrap(~covariate, scales = "free_x") +
  scale_colour_manual(values = SEX_COLORS) +
  labs(x = NULL, y = "log coverage", colour = NULL,
       title = "Round 2: log coverage vs candidate covariates (circles: flagged)")

# Everything correlates with everything (rich countries have more internet, more GDP,
# longer lives, lie further from the equator). Let the data decide via cross-validation,
# and leave the flagged anomalies out of training (they come from a different process).
#
# Leave-one-COUNTRY-out CV: both sexes of a country are held out together -- otherwise
# the model "sees" the country's idiosyncrasy through the other sex.

loco_cv <- function(data, fit_fun) {
  # fit_fun(train) must return a function(newdata) -> predictions
  pred <- rep(NA_real_, nrow(data))
  for (iso in unique(data$iso3)) {
    test <- data$iso3 == iso
    pred[test] <- fit_fun(data[!test, ])(data[test, ])
  }
  pred
}

lm_fitter <- function(formula) function(train) {
  m <- lm(formula, data = train)
  function(new) predict(m, new)
}

FORMULAS <- list(
  "global factor"   = y ~ 1,
  "net"             = y ~ log_net,
  "net + sex"       = y ~ log_net + fem_lognet,
  "net + sex + more" = y ~ log_net + fem_lognet + log_gdp + urban_pct + life_exp + abs_lat,
  "gdp + sex (wrong driver)" = y ~ log_gdp + female:log_gdp
)

t2_clean <- t2 |> filter(!anomaly)
t2 |> filter(anomaly) |> distinct(country)    # left out of training

cv_errors <- map(FORMULAS, \(f) t2_clean$y - loco_cv(t2_clean, lm_fitter(f)))
if (requireNamespace("ranger", quietly = TRUE)) {   # optional: random forest
  rf_fitter <- function(train) {
    m <- ranger::ranger(y ~ net + female + log_gdp + urban_pct + life_exp + abs_lat,
                        data = train, num.trees = 500, min.node.size = 3, seed = 1)
    function(new) predict(m, new)$predictions
  }
  cv_errors[["random forest"]] <- t2_clean$y - loco_cv(t2_clean, rf_fitter)
}
imap(cv_errors, \(e, k) tibble(model = k, cv_bias = mean(e), cv_MALE = mean(abs(e)), cv_RMSLE = sqrt(mean(e^2)))) |>
  list_rbind() |>
  arrange(cv_RMSLE)

# The simple internet + sex model is (close to) the best: extra covariates add variance
# with only ~50 countries, and a random forest cannot extrapolate beyond its training range.

m2 <- lm(y ~ log_net + fem_lognet, data = t2_clean)
summary(m2)
b <- coef(m2)
cat(sprintf("coverage of men   ~ %.2f * net^%.2f\ncoverage of women ~ %.2f * net^%.2f\n",
            exp(b[1]), b[2], exp(b[1]), b[2] + b[3]))
results[["3 internet + sex (r2)"]] <- d$users / exp(predict(m2, d))
results[["3 global factor (r2)"]] <- d$users / exp(mean(t2_clean$y))
m_more <- lm(FORMULAS[["net + sex + more"]], data = t2_clean)
results[["3 net + sex + more (r2)"]] <- d$users / exp(predict(m_more, d))

# Any structure left in the residuals?
t2_clean |>
  mutate(resid = residuals(m2)) |>
  pivot_longer(c(log_net, log_gdp, abs_lat), names_to = "covariate", values_to = "x") |>
  ggplot(aes(x, resid)) +
  geom_hline(yintercept = 0, colour = GREY) +
  geom_point(colour = BLUE) +
  facet_wrap(~covariate, scales = "free_x") +
  labs(x = NULL, y = "residual (log)", title = "Residuals of the internet + sex model")
sd_resid <- sigma(m2)
sd_resid   # the part of the bias we cannot explain with covariates


# ---- 4. A second estimator that ignores Connectly ---------------------------
# We know each country's total population. What share of it is the target group?
# That share follows the population structure, which is well predicted by life
# expectancy, region, GDP. Such a model is completely independent of Connectly's
# biases -- and the natural fallback for flagged countries.
# (Students may realise here that the target group is an age group.)

t2 <- t2 |> mutate(share = log(truth_r2 / pop_total))
DEMO <- share ~ life_exp + log_gdp + urban_pct + female   # (region dummies: too few countries per region)
demo_err <- t2$share - loco_cv(t2, \(train) {
  m <- lm(DEMO, data = train)
  function(new) predict(m, new)
})
sd_demo <- sqrt(mean(demo_err^2))
m_demo <- lm(DEMO, data = t2)
summary(m_demo)
est_demo <- d$pop_total * exp(predict(m_demo, d))
results[["4 demographic model only (r2)"]] <- est_demo
sd_demo

# ---- 5. Combine both estimators --------------------------------------------
# Precision weighting: two independent estimates with
#     (log-scale) error SDs s1 and s2 get weights proportional to 1/s^2.
#     For flagged rows the Connectly weight is zero.
#     (The simplest version of what a Bayesian model or a Kalman filter does.)

cv_conn <- t2_clean$y - loco_cv(t2_clean, lm_fitter(y ~ log_net + fem_lognet))
sd_conn <- sqrt(mean(cv_conn^2))
w <- sd_demo^2 / (sd_conn^2 + sd_demo^2)
cat(sprintf("CV RMSLE: Connectly-debiased %.3f, demographic %.3f -> weight on Connectly %.2f\n",
            sd_conn, sd_demo, w))

log_conn <- log(results[["3 internet + sex (r2)"]])
w_row <- if_else(d$anomaly, 0, w)
log_comb <- w_row * log_conn + (1 - w_row) * log(est_demo)
results[["3b internet + sex, flagged -> demo (r2)"]] <- if_else(d$anomaly, est_demo, results[["3 internet + sex (r2)"]])
results[["5 combined (r2)"]] <- exp(log_comb)

# uncertainty of the combination (assuming independent errors) -> 90% intervals
sd_comb <- if_else(d$anomaly, sd_demo, sqrt(1 / (1 / sd_conn^2 + 1 / sd_demo^2)))
final <- d |>
  select(iso3, country, sex, users) |>
  mutate(estimate = round(exp(log_comb)),
         lo90 = round(exp(log_comb - 1.645 * sd_comb)),
         hi90 = round(exp(log_comb + 1.645 * sd_comb)),
         flagged = d$anomaly)
write_csv(final, file.path(ins, "example_submission.csv"))
final |> slice_max(estimate, n = 8)


# ---- 6. Instructor only: reveal the full ground truth -----------------------
# Up to here we only used what students have. Now compare every method with the truth
# for all countries, and for countries NOT in any validation set (honest out-of-sample).

gt <- read_csv(file.path(ins, "ground_truth_and_bias.csv"), show_col_types = FALSE)
params <- jsonlite::read_json(file.path(ins, "bias_parameters.json"))
truth_all <- select(gt, iso3, sex, true_count)
truth_oos <- filter(truth_all, !iso3 %in% val2$iso3)

comparison <- c(
  imap(results, \(est, k) score(est, truth_all, k) |> mutate(set = "all countries")),
  imap(results, \(est, k) score(est, truth_oos, k) |> mutate(set = "not validated"))
) |>
  list_rbind(names_to = NULL) |>
  select(-n) |>
  pivot_wider(names_from = set, values_from = c(bias, MALE, RMSLE))
print(comparison, width = Inf)

str(params[c("base", "b_net", "b_fem", "sd_country", "sd_noise", "blocked")])
cat(sprintf("estimated: base %.2f, b_net %.2f, b_fem %.2f, residual sd %.2f\n",
            exp(b[1]), b[2], b[3], sd_resid))
sort(unique(d$iso3[d$anomaly]))   # what we flagged

truth <- truth_for(truth_all)
mean(truth >= final$lo90 & truth <= final$hi90)   # 90% interval coverage

c("1 global factor (r1)", "3 internet + sex (r2)", "5 combined (r2)") |>
  map(\(k) d |> transmute(sex, internet_pct = 100 * net, method = k, err = log(results[[k]] / truth))) |>
  list_rbind() |>
  ggplot(aes(internet_pct, err, colour = sex)) +
  geom_hline(yintercept = 0, colour = GREY) +
  geom_point(size = 1.3, alpha = 0.8) +
  facet_wrap(~method) +
  coord_cartesian(ylim = c(-3, 3)) +
  scale_colour_manual(values = SEX_COLORS) +
  labs(x = "internet users (%, incl. imputed)", y = "log error (estimate / truth)", colour = NULL,
       title = "Errors against the full ground truth")


# ---- 7. Reasoning recap and things to try -----------------------------------
# What worked
# * Look first, model later: the display floor, blocked countries and the gender gap
#   are visible without ground truth.
# * Simple structural models (power law in internet use, different for women) beat
#   flexible black boxes with ~50 validation countries.
# * Cross-validate by country, not by row.
# * Do not train on anomalies; give them a fallback.
# * Combine independent sources: the debiased digital trace and a demographic model.
#
# What the validation set does to you
# * Round 1 (10 rich OECD countries) cannot identify the internet slope: any answer is
#   extrapolation and rests on assumptions ("who validates the validation set?").
# * How the validation sample was selected matters as much as its size.
#
# Further things to try
# 1. Multilevel model with region random effects (lme4::lmer, brms) -- partial pooling.
# 2. Bayesian power law with an informative prior on the slope (b ~ 1), updated by
#    round 1, then round 2 (brms / rstanarm).
# 3. Calibration of interval estimates (are 90% intervals right 90% of the time?).
# 4. Other loss functions: population-weighted errors if large countries matter more.
# 5. Use the female/male ratio as an internal consistency check.
# 6. Predict without any validation data: assume coverage = internet share. How far off?
# 7. Leakage: total population and the validation data come from the same source --
#    in reality the "truth" is an estimate with its own errors.
