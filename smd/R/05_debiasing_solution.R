# =============================================================================
# De-biasing a digital-trace dataset: worked solution (instructor)
# =============================================================================
#
# Setting: we scraped the (fictional) academic social network "AcademiNet":
#   * profiles of researchers per country of affiliation and sex (`profiles`)
#   * profiles whose affiliation moved from one country to another in 2022 (`moves`)
# For some countries we know the true numbers (from an official source).
# Goals: (A) estimate the number of researchers for ALL countries and both sexes,
#        (B) estimate the number of moves for ALL corridors.
#
# This script goes through the steps a careful analyst might take, including dead ends.
# Section 9 (instructor only) compares everything with the full ground truth.
# Run from the smd/ project root (open smd.Rproj), section by section.
# The comments describe what you see in the "medium" variant.

library(tidyverse)
source("R/plot_theme.R")

VARIANT <- "medium"   # "easy", "medium" or "hard"
stu <- file.path("data", VARIANT, "students")
ins <- file.path("data", VARIANT, "instructor")

profiles <- read_csv(file.path(stu, "academinet_profiles.csv"), show_col_types = FALSE)
moves <- read_csv(file.path(stu, "academinet_moves.csv"), show_col_types = FALSE)
cov <- read_csv(file.path(stu, "covariates.csv"), show_col_types = FALSE)
val1 <- read_csv(file.path(stu, "validation_round1.csv"), show_col_types = FALSE)
val2 <- read_csv(file.path(stu, "validation_round2.csv"), show_col_types = FALSE)
valm1 <- read_csv(file.path(stu, "validation_moves_round1.csv"), show_col_types = FALSE)
valm2 <- read_csv(file.path(stu, "validation_moves_round2.csv"), show_col_types = FALSE)

d <- profiles |>
  left_join(cov, by = c("iso3", "country")) |>
  mutate(female = as.numeric(sex == "female"))


# ---- 0. How do we measure "good"? -------------------------------------------
# We work on the log scale: log(est / true) = 0.1 means ~10% too high.
# Log errors treat over- and underestimation symmetrically and do not let the USA
# and China dominate.
#   bias  = mean log error (systematic over/underestimation)
#   MALE  = mean absolute log error (~ typical % error)
#   RMSLE = root mean squared log error (punishes big misses)

truth_for <- function(val) {
  d |> select(iso3, sex) |> left_join(select(val, iso3, sex, true_count), by = c("iso3", "sex")) |> pull(true_count)
}

score <- function(est, truth, method = "") {
  e <- log(est / truth)[!is.na(truth)]
  tibble(method, n = length(e), bias = mean(e), MALE = mean(abs(e)), RMSLE = sqrt(mean(e^2)))
}

results <- list()    # collects every method's estimate for the final comparison
results[["0 raw profiles"]] <- d$profiles
score(d$profiles, truth_for(val1), "raw profiles vs round 1")


# =============================================================================
# PART A: number of researchers
# =============================================================================

# ---- 1. Look at the data before touching the validation set ----------------
# Is there anything to compare with, without ground truth? UNESCO publishes
# "researchers in R&D per million inhabitants" -- a different definition (R&D staff,
# not publishing researchers) and missing for ~1 in 5 countries, but independent of AcademiNet.

d <- d |> mutate(unesco = researchers_per_mio * pop_total / 1e6 / 2)   # per sex, assuming 50:50

ggplot(d, aes(gdp_pc_ppp, profiles / unesco, colour = sex)) +
  geom_point(alpha = 0.8) +
  geom_text(data = filter(d, sex == "male", iso3 %in% c("CHN", "IRN", "RUS", "BLR")),
            aes(label = country), hjust = -0.1, size = 3, colour = INK2) +
  scale_x_log10() + scale_y_log10() +
  scale_colour_manual(values = SEX_COLORS) +
  labs(x = "GDP per capita PPP", y = "profiles / UNESCO researchers", colour = NULL,
       title = "AcademiNet covers rich countries better")

# What we see -- and what we suspect:
# 1. Profiles per UNESCO researcher rise with GDP: the platform is used where research
#    is well funded. Roughly linear on the log-log scale -> a multiplicative bias.
#    It seems to level off among the richest countries.
# 2. Women are further below in poorer countries -> the bias differs by sex.
# 3. Outliers far below the cloud: China, Iran -- the platform is probably blocked there.
#    No smooth correction will fix these.
# 4. Many rows at exactly 10: looks like a display floor ("< 10 profiles").
# 5. Missing covariate values: GDP for a few countries, UNESCO for many.

d |> filter(profiles == 10) |> distinct(country)
table(significant_digits = nchar(str_remove(as.character(d$profiles), "0+$")))  # rounded to 2 digits: ignorable
d |> filter(is.na(gdp_pc_ppp)) |> distinct(country)

# The female share is informative too: it is lowest in poor countries -- partly real
# (fewer women in research), partly platform bias. Without ground truth we cannot separate the two.
profiles |>
  pivot_wider(names_from = sex, values_from = profiles) |>
  left_join(cov, by = c("iso3", "country")) |>
  ggplot(aes(gdp_pc_ppp, female / (female + male))) +
  geom_point(colour = AQUA) +
  scale_x_log10() +
  labs(x = "GDP per capita PPP", y = "female share of profiles", title = "Gender gap among profiles")


# ---- 1b. Data preparation that needs no validation data --------------------
# * Impute missing GDP from similar countries (regression on internet use,
#   urbanisation, life expectancy, region), on the log scale.
# * Flag anomalies with a robust regression of log(profiles / UNESCO researchers) on GDP
#   and sex. Blocking a platform affects a whole country, so we average the residuals of
#   both sexes and look for countries FAR BELOW expectation (robust z < -3). Countries
#   without UNESCO data cannot be checked this way.
# * Rows at the floor of 10 are censored: the true number of profiles is somewhere below 10.
# Flagged and floored rows must not be used to *train* a correction; their estimates need
# another source (blocked) or a different treatment (floored).

imp <- cov |>
  mutate(log_gdp = log(gdp_pc_ppp),
         across(c(internet_pct, urban_pct, life_exp), \(x) replace_na(x, mean(x, na.rm = TRUE))))
imp_fit <- lm(log_gdp ~ region + internet_pct + urban_pct + life_exp, data = imp)
summary(imp_fit)$r.squared
imp <- imp |> mutate(log_gdp = coalesce(log_gdp, predict(imp_fit, imp)))
imp |> filter(is.na(gdp_pc_ppp)) |> transmute(country, gdp = round(exp(log_gdp)))

d <- d |>
  left_join(select(imp, iso3, log_gdp), by = "iso3") |>
  mutate(fem_loggdp = female * log_gdp,
         internet_pct = replace_na(internet_pct, median(internet_pct, na.rm = TRUE)),
         tertiary = replace_na(tertiary_enrol_pct, median(tertiary_enrol_pct, na.rm = TRUE)),
         abs_lat = replace_na(abs(lat), median(abs(lat), na.rm = TRUE)))

robust <- MASS::rlm(log(profiles / unesco) ~ log_gdp + fem_loggdp, data = d, maxit = 100,
                    na.action = na.exclude)
res <- residuals(robust)
d <- d |>
  mutate(res = res) |>
  mutate(robust_z = (mean(res) - median(!!res, na.rm = TRUE)) / mad(!!res, na.rm = TRUE),
         .by = iso3) |>
  mutate(blocked = replace_na(robust_z < -3, FALSE),
         floored = profiles <= 10,
         anomaly = blocked | floored)
d |> filter(robust_z < -2 | floored) |>
  select(country, sex, gdp_pc_ppp, robust_z, blocked, floored) |>
  arrange(robust_z)

# Look at the list before trusting it:
# * China, Iran: far below expectation -> platform blocked (plausible). Iran is only at
#   z ~ -3.4: the yardstick (UNESCO) is itself noisy, so a strict threshold would miss it.
# * Next in line (z ~ -2) are ordinary countries: there is a clear gap.
# * Rows at the display floor: women in poor countries with few researchers.


# ---- 2. Round 1: ten OECD countries -----------------------------------------

d <- d |> mutate(truth_r1 = truth_for(val1), truth_r2 = truth_for(val2))
t1 <- d |> filter(!is.na(truth_r1)) |> mutate(y = log(profiles / truth_r1))   # y = log coverage

# 2a. One correction factor for everybody: assumes the same coverage everywhere,
#     which we already know is wrong.
exp(mean(t1$y))
results[["1 global factor (r1)"]] <- d$profiles / exp(mean(t1$y))

# 2b. Regress coverage on GDP: log(coverage) = a + b * log(gdp) (+ gender gap),
#     i.e. a power law in GDP.
m_r1 <- lm(y ~ log_gdp + fem_loggdp, data = t1)
coef(m_r1)
results[["2 GDP regression (r1)"]] <- d$profiles / exp(predict(m_r1, d))
range(t1$gdp_pc_ppp)              # GDP range in round 1 ...
range(d$gdp_pc_ppp, na.rm = TRUE)  # ... vs overall

# Problem: extrapolation. Round 1 only covers middle- and high-income countries, half of them
# in the flat part of the curve. The slope is estimated from a few points, it is uncertain,
# and we apply it to countries with GDP of 2,000 $ -- far outside the data.

# 2c. Use ANOTHER kind of validation data: the moves. Every corridor that starts or ends
#     in a round-1 country is validated -- and the partner country can be ANY country.
#     Assumption: a move is visible if the researcher is visible in both countries,
#       coverage(o -> d) = r * sqrt(c_o * c_d)
#     so log coverage of a corridor depends on log GDP of BOTH ends, each with half the
#     slope of the stock coverage. A Poisson GLM handles the zeros and small counts:
#       moves ~ Poisson(true_moves * exp(a + beta * (h_from + h_to)))
#     where h = min(log(gdp / K), 0) allows coverage to level off above GDP = K.

hinge <- function(log_gdp, K) pmin(log_gdp - log(K), 0)
cty <- d |> distinct(iso3, log_gdp, abs_lat, lat, lon)
lg <- set_names(cty$log_gdp, cty$iso3)

blocked_iso <- unique(d$iso3[d$blocked])
mv1 <- moves |>
  inner_join(valm1, by = c("from", "to")) |>
  filter(!from %in% blocked_iso, !to %in% blocked_iso)   # USA -> China would dominate the fit
fit_moves <- function(K, data) {
  glm(moves ~ I(hinge(lg[from], K) + hinge(lg[to], K)), offset = log(true_moves),
      family = poisson, data = data)
}
K_grid <- c(20, 30, 40, 50, 60, 80, 1000) * 1000
dev <- map_dbl(K_grid, \(K) deviance(fit_moves(K, mv1)))
tibble(K = K_grid, deviance = dev)
K1 <- K_grid[which.min(dev)]
beta <- coef(fit_moves(K1, mv1))[2]
cat(sprintf("round-1 moves: coverage levels off at GDP ~ %d, stock slope 2 * beta = %.2f\n", K1, 2 * beta))

# Now fix the stock slope to 2 * beta and estimate only the level from the ten round-1
# countries. The moves (both sexes together) say nothing about the gender gap, and the slope
# is that of an average of women and men.
d <- d |> mutate(h1 = hinge(log_gdp, K1))
t1 <- t1 |> mutate(h1 = hinge(log_gdp, K1))
m_r1_moves <- lm(y ~ 1 + offset(2 * beta * h1), data = t1)
results[["2c slope from moves (r1)"]] <- d$profiles / exp(predict(m_r1_moves, d))

grid <- tibble(log_gdp = log(seq(1500, 130000, length.out = 200)), fem_loggdp = 0,
               h1 = hinge(log_gdp, K1))
bind_rows(
  grid |> mutate(model = "power law from 10 countries", coverage = exp(predict(m_r1, grid))),
  grid |> mutate(model = "slope from the moves", coverage = exp(predict(m_r1_moves, grid)))
) |>
  ggplot(aes(exp(log_gdp), coverage)) +
  geom_line(aes(colour = model), linewidth = 0.9) +
  geom_point(data = t1, aes(y = exp(y), shape = sex), colour = BLUE) +
  scale_x_log10() + scale_y_log10() +
  scale_colour_manual(values = c(ORANGE, AQUA)) +
  labs(x = "GDP per capita PPP", y = "profiles / true count", colour = NULL, shape = NULL,
       title = "Round 1: same ten countries, very different extrapolations")

map(names(results), \(k) score(results[[k]], d$truth_r1, k)) |> list_rbind()

# Both lines fit the ten points about equally well -- the in-sample score cannot tell
# which one extrapolates better. A non-representative validation set cannot speak about
# where it has no observations: we need assumptions, or validation data of another kind
# that reaches further (here: corridors to poorer countries).
# Discussion: is the "visible in both countries" assumption plausible? What if it is wrong?


# ---- 3. Round 2: ~35 countries from all regions -----------------------------

t2 <- d |> filter(!is.na(truth_r2)) |> mutate(y = log(profiles / truth_r2))

t2 |>
  mutate(log10_gdp = log10(gdp_pc_ppp), log10_pop = log10(pop_total)) |>
  pivot_longer(c(log10_gdp, internet_pct, tertiary, life_exp, abs_lat, log10_pop),
               names_to = "covariate", values_to = "x") |>
  ggplot(aes(x, y)) +
  geom_point(aes(colour = sex), alpha = 0.8) +
  geom_point(data = \(df) filter(df, anomaly), shape = 1, size = 3.5) +
  facet_wrap(~covariate, scales = "free_x") +
  scale_colour_manual(values = SEX_COLORS) +
  labs(x = NULL, y = "log coverage", colour = NULL,
       title = "Round 2: log coverage vs candidate covariates (circles: flagged)")

# Everything correlates with everything (rich countries have more internet, more tertiary
# education, longer lives, lie further from the equator). Let the data decide via
# cross-validation, and leave the flagged anomalies out of training.
#
# Leave-one-COUNTRY-out CV: both sexes of a country are held out together -- otherwise
# the model "sees" the country's idiosyncrasy through the other sex.

loco_cv <- function(data, fit_fun, id = data$iso3) {
  # fit_fun(train) must return a function(newdata) -> predictions
  pred <- rep(NA_real_, nrow(data))
  for (g in unique(id)) {
    test <- id == g
    pred[test] <- fit_fun(data[!test, ])(data[test, ])
  }
  pred
}

lm_fitter <- function(formula) function(train) {
  m <- lm(formula, data = train)
  function(new) predict(m, new)
}

t2_clean <- t2 |> filter(!anomaly)
t2 |> filter(anomaly) |> distinct(country)    # left out of training

# Where does the curve level off? Cross-validate the knot K of the hinge.
cv_rmsle <- function(f, data = t2_clean) {
  e <- data$y - loco_cv(data, lm_fitter(f))
  sqrt(mean(e^2))
}
cv_K <- map_dbl(K_grid, \(K) cv_rmsle(y ~ hinge(log_gdp, K) + female:hinge(log_gdp, K)))
tibble(K = K_grid, cv_RMSLE = cv_K)
K2 <- K_grid[which.min(cv_K)]
d <- d |> mutate(h = hinge(log_gdp, K2), fem_h = female * h)
t2_clean <- t2_clean |> mutate(h = hinge(log_gdp, K2), fem_h = female * h)

FORMULAS <- list(
  "global factor"   = y ~ 1,
  "gdp"             = y ~ log_gdp,
  "gdp + sex"       = y ~ log_gdp + fem_loggdp,
  "gdp hinge + sex" = y ~ h + fem_h,
  "gdp hinge + sex + more" = y ~ h + fem_h + internet_pct + tertiary + life_exp + abs_lat,
  "internet + sex (wrong driver)" = y ~ internet_pct + female:internet_pct
)
cv_errors <- map(FORMULAS, \(f) t2_clean$y - loco_cv(t2_clean, lm_fitter(f)))
if (requireNamespace("ranger", quietly = TRUE)) {   # optional: random forest
  rf_fitter <- function(train) {
    m <- ranger::ranger(y ~ log_gdp + female + internet_pct + tertiary + life_exp + abs_lat,
                        data = train, num.trees = 500, min.node.size = 3, seed = 1)
    function(new) predict(m, new)$predictions
  }
  cv_errors[["random forest"]] <- t2_clean$y - loco_cv(t2_clean, rf_fitter)
}
imap(cv_errors, \(e, k) tibble(model = k, cv_bias = mean(e), cv_MALE = mean(abs(e)), cv_RMSLE = sqrt(mean(e^2)))) |>
  list_rbind() |>
  arrange(cv_RMSLE)

# The simple GDP (hinge) + sex model is (close to) the best: extra covariates add variance
# with only ~35 countries, and a random forest cannot extrapolate beyond its training range.

m2 <- lm(y ~ h + fem_h, data = t2_clean)
summary(m2)
b <- coef(m2)
cat(sprintf("coverage of men   ~ %.2f * min(GDP / %d, 1)^%.2f\ncoverage of women ~ %.2f * min(GDP / %d, 1)^%.2f\n",
            exp(b[1]), K2, b[2], exp(b[1]), K2, b[2] + b[3]))
results[["3 GDP hinge + sex (r2)"]] <- d$profiles / exp(predict(m2, d))
results[["3 global factor (r2)"]] <- d$profiles / exp(mean(t2_clean$y))
m_lin <- lm(FORMULAS[["gdp + sex"]], data = t2_clean)
results[["3 GDP power law + sex (r2)"]] <- d$profiles / exp(predict(m_lin, d))

# Any structure left in the residuals?
t2_clean |>
  mutate(resid = residuals(m2)) |>
  pivot_longer(c(log_gdp, internet_pct, abs_lat), names_to = "covariate", values_to = "x") |>
  ggplot(aes(x, resid)) +
  geom_hline(yintercept = 0, colour = GREY) +
  geom_point(colour = BLUE) +
  facet_wrap(~covariate, scales = "free_x") +
  labs(x = NULL, y = "residual (log)", title = "Residuals of the GDP hinge + sex model")
sd_resid <- sigma(m2)
sd_resid   # the part of the bias we cannot explain with covariates


# ---- 4. A second estimator that ignores AcademiNet --------------------------
# How many researchers does a country have per inhabitant? That depends on GDP,
# tertiary education, R&D spending -- and UNESCO counts R&D staff directly, where available.
# Calibrate both against the validation data. Such a model is independent of
# AcademiNet's biases -- and the natural fallback for flagged countries.

d <- d |> mutate(log_unesco_pc = log(unesco / pop_total), has_unesco = !is.na(unesco))
t2 <- t2 |>
  mutate(share = log(truth_r2 / pop_total)) |>
  left_join(select(d, iso3, sex, log_unesco_pc, has_unesco), by = c("iso3", "sex"))
DEMO_U <- share ~ log_unesco_pc + log_gdp + female   # with UNESCO
DEMO_N <- share ~ log_gdp + tertiary + female        # without UNESCO

demo_fit <- function(train) {
  mu <- lm(DEMO_U, data = filter(train, has_unesco))
  mn <- lm(DEMO_N, data = train)
  function(new) if_else(new$has_unesco, predict(mu, new), predict(mn, new))
}
demo_err <- t2$share - loco_cv(t2, demo_fit)
sd_demo_u <- sqrt(mean(demo_err[t2$has_unesco]^2))
sd_demo_n <- sqrt(mean(demo_err[!t2$has_unesco]^2))
c(with_unesco = sd_demo_u, without = sd_demo_n)
est_demo <- d$pop_total * exp(demo_fit(t2)(d))
sd_demo <- if_else(d$has_unesco, sd_demo_u, sd_demo_n)
results[["4 'official' model only (r2)"]] <- est_demo

# ---- 5. Combine both estimators --------------------------------------------
# Floored rows: the platform shows "< 10", so the true number of profiles is 1-9.
#     Plug in 5 and divide by the predicted coverage. The error of that guess is about
#     the SD of a log-uniform on 1-10: log(10) / sqrt(12) = 0.66.
# Precision weighting: two independent estimates with
#     (log-scale) error SDs s1 and s2 get weights proportional to 1/s^2.
#     For blocked countries the AcademiNet weight is zero.
#     (The simplest version of what a Bayesian model or a Kalman filter does.)

cv_conn <- t2_clean$y - loco_cv(t2_clean, lm_fitter(y ~ h + fem_h))
sd_conn <- sqrt(mean(cv_conn^2))
sd_conn_row <- case_when(d$blocked ~ Inf, d$floored ~ log(10) / sqrt(12), .default = sd_conn)
w <- sd_demo^2 / (sd_conn_row^2 + sd_demo^2)
cat(sprintf("CV RMSLE: AcademiNet-debiased %.3f, official model %.3f / %.3f -> weight on AcademiNet %.2f / %.2f\n",
            sd_conn, sd_demo_u, sd_demo_n, sd_demo_u^2 / (sd_conn^2 + sd_demo_u^2),
            sd_demo_n^2 / (sd_conn^2 + sd_demo_n^2)))

coverage_hat <- exp(predict(m2, d))
est_conn <- if_else(d$floored, 5, d$profiles) / coverage_hat
results[["3b GDP hinge + sex, floored = 5, blocked -> official (r2)"]] <- if_else(d$blocked, est_demo, est_conn)
log_comb <- if_else(d$blocked, log(est_demo), w * log(est_conn) + (1 - w) * log(est_demo))
results[["5 combined (r2)"]] <- exp(log_comb)

# uncertainty of the combination (assuming independent errors) -> 90% intervals
sd_comb <- sqrt(1 / (1 / sd_conn_row^2 + 1 / sd_demo^2))
final <- d |>
  select(iso3, country, sex, profiles) |>
  mutate(estimate = round(exp(log_comb)),
         lo90 = round(exp(log_comb - 1.645 * sd_comb)),
         hi90 = round(exp(log_comb + 1.645 * sd_comb)),
         blocked = d$blocked, floored = d$floored)
write_csv(final, file.path(ins, "example_submission_researchers.csv"))
final |> slice_max(estimate, n = 8)


# =============================================================================
# PART B: moves between countries
# =============================================================================

# ---- 6. What do we know about the coverage of a corridor? -------------------
# From Part A we have, for every country, an estimate of the number of researchers and
# hence an implied coverage: c = profiles / estimated researchers (both sexes).
# This also works for flagged countries (blocked: tiny c).
# Assumption (as in 2c): coverage(o -> d) = r * c_o^a * c_d^a, with a = 1/2.
# Check it -- and estimate r -- with the round-2 validation moves.

c_hat <- final |>
  summarise(c = sum(profiles) / sum(estimate), researchers = sum(estimate), .by = iso3)
m <- moves |>
  left_join(rename_with(c_hat, \(x) paste0(x, "_from")), by = c(from = "iso3_from")) |>
  left_join(rename_with(c_hat, \(x) paste0(x, "_to")), by = c(to = "iso3_to")) |>
  mutate(log_c_from = log(c_from), log_c_to = log(c_to))
m <- m |>
  left_join(valm1, by = c("from", "to")) |> rename(truth_r1 = true_moves) |>
  left_join(valm2, by = c("from", "to")) |> rename(truth_r2 = true_moves)
tm2 <- m |> filter(!is.na(truth_r2))
nrow(tm2)   # validated corridors (from or to a round-2 country)

free <- glm(moves ~ log_c_from + log_c_to, offset = log(truth_r2), family = quasipoisson, data = tm2)
coef(free)   # slopes close to 0.5 each? -> the assumption holds roughly
fixed <- glm(moves ~ 1, offset = log(truth_r2) + 0.5 * log_c_from + 0.5 * log_c_to,
             family = quasipoisson, data = tm2)
r_hat <- exp(coef(fixed)[1])
r_hat   # share of movers who update their profile
summary(fixed)$dispersion   # > 1: more variation than Poisson

ggplot(tm2, aes(r_hat * sqrt(c_from * c_to), (moves + 0.5) / truth_r2)) +
  geom_abline(colour = GREY, linetype = "dashed") +
  geom_point(colour = BLUE, alpha = 0.5) +
  scale_x_log10() + scale_y_log10() +
  labs(x = "predicted corridor coverage r * sqrt(c_from * c_to)", y = "(moves + 0.5) / true moves",
       title = "Round 2: corridor coverage follows from the country coverages")

m <- m |> mutate(cov_flow = r_hat * sqrt(c_from * c_to))

score_m <- function(est, truth, method = "") score(est, truth, method)
results_m <- list()
results_m[["0 raw moves"]] <- pmax(m$moves, 0.5)

# 7a. Divide by the predicted coverage. Zero moves would give zero: add 0.5 first.
results_m[["1 moves / coverage"]] <- (m$moves + 0.5) / m$cov_flow

# 7b. A second estimator that does not use the corridor's own scraped count:
#     * migration is reciprocal: the (debiased) moves in the OPPOSITE direction are a good
#       predictor -- and their Poisson noise is independent of this corridor's;
#     * a gravity model for the rest: moves grow with the number of researchers at both
#       ends and fall with distance (Part-A estimates of the researchers).
#     Fitted (quasi-Poisson) on the round-2 validation corridors. Leave-one-corridor-out is
#     too optimistic here (corridors share countries); we hold out all corridors of one
#     validation country at a time.
haversine <- function(lat1, lon1, lat2, lon2) {
  rad <- pi / 180
  a <- sin((lat2 - lat1) * rad / 2)^2 + cos(lat1 * rad) * cos(lat2 * rad) * sin((lon2 - lon1) * rad / 2)^2
  12742 * asin(sqrt(a))
}
latlon <- cty |> mutate(lat = replace_na(lat, 0), lon = replace_na(lon, 0))
m <- m |>
  left_join(select(latlon, iso3, lat_f = lat, lon_f = lon), by = c(from = "iso3")) |>
  left_join(select(latlon, iso3, lat_t = lat, lon_t = lon), by = c(to = "iso3")) |>
  mutate(log_dist = log(haversine(lat_f, lon_f, lat_t, lon_t) + 100),
         log_r_from = log(researchers_from), log_r_to = log(researchers_to),
         lg_from = lg[from], lg_to = lg[to])
reverse <- m |>
  select(from = to, to = from, moves_rev = moves, cov_rev = cov_flow) |>   # swapped direction
  mutate(log_rev = log((moves_rev + 0.5) / cov_rev))
m <- m |>
  left_join(select(reverse, from, to, log_rev), by = c("from", "to")) |>
  mutate(has_rev = !is.na(log_rev), log_rev = replace_na(log_rev, 0))
mean(m$has_rev)   # share of corridors whose reverse direction is also in the list
tm2 <- m |> filter(!is.na(truth_r2))

GRAVITY <- truth_r2 ~ has_rev + log_rev + log_r_from + log_r_to + log_dist + lg_from + lg_to
grav_fit <- function(train) {
  g <- glm(GRAVITY, family = quasipoisson, data = train)
  function(new) predict(g, new, type = "link")
}
v2c <- unique(val2$iso3)
hold <- if_else(tm2$from %in% v2c, tm2$from, tm2$to)    # group corridors by their validated end
grav_err <- log(tm2$truth_r2) - loco_cv(tm2, grav_fit, id = hold)
sd_grav <- sqrt(mean(grav_err^2))
log_grav <- grav_fit(tm2)(m)
results_m[["2 reverse corridor + gravity"]] <- exp(log_grav)

# 7c. Combine. The log of (moves + 0.5) / coverage has a Poisson part ~ 1 / (moves + 0.5)
#     plus the error of the coverage model; estimate the latter from the validation corridors.
e_ratio <- log((tm2$moves + 0.5) / tm2$cov_flow / tm2$truth_r2)
sd_cov_flow <- sqrt(max(mean(e_ratio^2) - mean(1 / (tm2$moves + 0.5)), 0.01))
var_ratio <- 1 / (m$moves + 0.5) + sd_cov_flow^2
w_m <- sd_grav^2 / (sd_grav^2 + var_ratio)
c(sd_gravity = sd_grav, sd_coverage = sd_cov_flow)
log_comb_m <- w_m * log(results_m[["1 moves / coverage"]]) + (1 - w_m) * log_grav
results_m[["3 combined"]] <- exp(log_comb_m)

ggplot(m, aes(moves + 0.5, w_m)) +
  geom_point(colour = BLUE, alpha = 0.4) +
  scale_x_log10() +
  labs(x = "scraped moves + 0.5", y = "weight on the scraped moves",
       title = "Small corridors lean on the model, large ones on their own data")

sd_comb_m <- sqrt(1 / (1 / var_ratio + 1 / sd_grav^2))
final_m <- m |>
  select(from, to, moves) |>
  mutate(estimate = round(exp(log_comb_m), 1),
         lo90 = round(exp(log_comb_m - 1.645 * sd_comb_m), 1),
         hi90 = round(exp(log_comb_m + 1.645 * sd_comb_m), 1))
write_csv(final_m, file.path(ins, "example_submission_moves.csv"))

imap(results_m, \(est, k) score_m(est, m$truth_r2, k)) |> list_rbind()   # in-sample (optimistic)


# ---- 8. Instructor only: reveal the full ground truth -----------------------
# Up to here we only used what students have. Now compare every method with the truth
# for all countries / corridors, and for those NOT in any validation set (out-of-sample).

gt <- read_csv(file.path(ins, "ground_truth_and_bias.csv"), show_col_types = FALSE)
gtm <- read_csv(file.path(ins, "ground_truth_moves.csv"), show_col_types = FALSE)
params <- jsonlite::read_json(file.path(ins, "bias_parameters.json"))
truth_all <- truth_for(gt)
oos <- !d$iso3 %in% val2$iso3

compare <- function(res, truth, oos) {
  c(
    imap(res, \(est, k) score(est, truth, k) |> mutate(set = "all")),
    imap(res, \(est, k) score(est[oos], truth[oos], k) |> mutate(set = "not validated"))
  ) |>
    list_rbind(names_to = NULL) |>
    select(-n) |>
    pivot_wider(names_from = set, values_from = c(bias, MALE, RMSLE))
}
print(compare(results, truth_all, oos), width = Inf)

str(params[c("base", "b_gdp", "b_fem", "sd_country", "sd_noise", "r_move", "blocked")])
cat(sprintf("estimated: base %.2f, slope %.2f, women extra %.2f, knot %d, residual sd %.2f, r %.2f\n",
            exp(b[1]), b[2], b[3], K2, sd_resid, r_hat))
sort(unique(d$iso3[d$anomaly]))   # what we flagged
mean(truth_all >= final$lo90 & truth_all <= final$hi90)   # 90% interval coverage

truth_m <- m |> select(from, to) |> left_join(gtm, by = c("from", "to")) |> pull(true_moves)
oos_m <- !(m$from %in% v2c | m$to %in% v2c)
print(compare(results_m, truth_m, oos_m), width = Inf)
mean(truth_m >= final_m$lo90 & truth_m <= final_m$hi90)  # 90% interval coverage, moves

c("1 global factor (r1)", "3 GDP hinge + sex (r2)", "5 combined (r2)") |>
  map(\(k) d |> transmute(sex, gdp = exp(log_gdp), method = k, err = log(results[[k]] / truth_all))) |>
  list_rbind() |>
  ggplot(aes(gdp, err, colour = sex)) +
  geom_hline(yintercept = 0, colour = GREY) +
  geom_point(size = 1.3, alpha = 0.8) +
  facet_wrap(~method) +
  scale_x_log10() +
  coord_cartesian(ylim = c(-3, 3)) +
  scale_colour_manual(values = SEX_COLORS) +
  labs(x = "GDP per capita PPP (incl. imputed)", y = "log error (estimate / truth)", colour = NULL,
       title = "Researchers: errors against the full ground truth")

tibble(true = truth_m, `moves / coverage` = results_m[["1 moves / coverage"]],
       combined = results_m[["3 combined"]]) |>
  pivot_longer(-true, names_to = "method", values_to = "estimate") |>
  ggplot(aes(true, estimate)) +
  geom_abline(colour = GREY, linetype = "dashed") +
  geom_point(colour = BLUE, alpha = 0.3, size = 1) +
  facet_wrap(~method) +
  scale_x_log10() + scale_y_log10() +
  labs(x = "true moves", y = "estimate", title = "Moves: estimates against the full ground truth")


# ---- 9. Reasoning recap and things to try -----------------------------------
# What worked
# * Look first, model later: the display floor, blocked countries and the gender gap
#   are visible without ground truth (with the help of an imperfect official statistic).
# * Simple structural models (power law in GDP that levels off, different for women)
#   beat flexible black boxes with ~35 validation countries.
# * Cross-validate by country, not by row (and for corridors: by validated country).
# * Do not train on anomalies; give them a fallback.
# * Combine independent sources: the debiased digital trace and an "official" model;
#   for small counts (moves) the weight shifts to the model automatically.
#
# What the validation set does to you
# * Round 1 (10 OECD countries) cannot identify the GDP slope on its own: any answer is
#   extrapolation and rests on assumptions ("who validates the validation set?").
# * Validation data of another kind (corridors to all kinds of countries) can reach
#   where the stock validation does not -- if you are willing to assume how they connect.
#
# Further things to try
# 1. Multilevel model with region random effects (lme4::lmer, brms) -- partial pooling.
# 2. One joint model for stocks and moves (shared country coverage), e.g. in brms/Stan.
# 3. Calibration of interval estimates (are 90% intervals right 90% of the time?).
# 4. Other loss functions: researcher-weighted errors if large countries matter more.
# 5. Negative binomial instead of quasi-Poisson for the moves; a gravity model with more terms
#    (common language, colonial ties, EU membership).
# 6. Predict without any validation data: assume profiles = researchers. How far off?
# 7. The "truth" is itself an estimate (here: from a bibliometric database) with its own biases.
