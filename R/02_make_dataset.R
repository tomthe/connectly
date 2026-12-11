# Build the ground truth, apply the hidden bias, write the "previously scraped" dataset.
# Run from the project root after 01_download.R.
#
# Story told to students: Connectly's Ads Manager shows the reachable audience (monthly active
# users, MAU) for any country x gender x age group. In class we scrape the current (2026) numbers;
# in addition, students get a dataset "scraped previously" for 2010, 2015, 2020 and 2026.
#
# Hidden truth: World Bank population by country, sex and 5-year age group (UN WPP estimates,
# projection for 2026). Everybody aged 20+ can be on Connectly.
#
# Bias model (no noise, no gender difference, the same in every year), per country c, year t,
# age group a:
#
#   coverage = age_factor(a) * net(c, t)
#   age_factor = (age - 20) / 80    linear: 0 % at exact age 20, 100 % at age 100,
#                                   evaluated at the middle of the age group
#                                   (20-24 -> 22.5 -> 3.1 %; 80+ -> mean age 85 assumed -> 81 %)
#   net        = share of internet users (WDI; gaps interpolated, 2026 extrapolated, see below)
#   users      = pop * coverage
#
# then, like the Ads Manager: the sum over the requested cells is rounded to 2 significant
# digits and floored at 1,000 (the website shows "< 1,000", the dataset contains 1000).

library(tidyverse)
library(jsonlite)

YEARS <- c(2010, 2015, 2020, 2026)
FLOOR <- 1000
AGE_ZERO <- 20        # coverage 0 at this exact age ...
AGE_FULL <- 100       # ... and 1 (times net) at this age
MEAN_AGE_80UP <- 85   # assumed mean age in the open age group 80+
MAX_TREND <- 0.3      # max. yearly increase of logit(internet share) when extrapolating
SCRAPE_AGES <- c("20-24", "25-29", "30-34", "35-39", "40-44", "45-49", "50-54", "55-59",
                 "60-64", "65+")   # as offered on the website (65+ = open)

OECD <- c("AUS", "AUT", "BEL", "CAN", "CHL", "COL", "CRI", "CZE", "DNK", "EST", "FIN",
          "FRA", "DEU", "GRC", "HUN", "ISL", "IRL", "ISR", "ITA", "JPN", "KOR", "LVA",
          "LTU", "LUX", "MEX", "NLD", "NZL", "NOR", "POL", "PRT", "SVK", "SVN", "ESP",
          "SWE", "CHE", "TUR", "GBR", "USA")

countries <- read_csv("data/raw/countries.csv", show_col_types = FALSE)
pop <- read_csv("data/raw/pop_age.csv", show_col_types = FALSE) |>
  filter(iso3 %in% countries$iso3, year %in% YEARS)
wdi <- read_csv("data/raw/wdi_long.csv", show_col_types = FALSE) |>
  filter(iso3 %in% countries$iso3)

# ---- ground truth: population 20+ by country, sex, age group, year ----
# keep countries with complete, positive age data in every year
complete <- pop |>
  summarise(ok = all(!is.na(pop) & pop > 0) && n() == length(YEARS) * 2 * 13, .by = iso3) |>
  filter(ok) |>
  pull(iso3)
truth <- pop |>
  filter(iso3 %in% complete) |>
  mutate(age_lower = as.numeric(str_sub(age, 1, 2)),
         age_mid = if_else(age == "80+", MEAN_AGE_80UP, age_lower + 2.5))

# ---- internet share for the four years ----
# WDI as published, 2005-2025. Per country on the logit scale: observed value if available,
# linear interpolation between observations, beyond the last (before the first) observation a
# linear trend fitted to the last (first) five observations, never decreasing and at most
# MAX_TREND per year (some countries jumped in their last observed years).
# Countries with fewer than two observations: the region median of the other countries.
fill_logit <- function(year, y, target) {
  ok <- which(!is.na(y))[order(year[!is.na(y)])]
  year <- year[ok]
  y <- y[ok]
  if (length(y) < 2) return(rep(NA_real_, length(target)))
  out <- approx(year, y, xout = target)$y
  trend <- function(i) min(max(0, coef(lm(y[i] ~ year[i]))[2]), MAX_TREND)
  n <- length(y)
  late <- target > max(year)
  early <- target < min(year)
  out[late] <- y[n] + trend(max(1, n - 4):n) * (target[late] - year[n])
  out[early] <- y[1] - trend(1:min(n, 5)) * (year[1] - target[early])
  out
}

net_obs <- wdi |>
  filter(indicator == "IT.NET.USER.ZS") |>
  mutate(logit = qlogis(pmin(pmax(value, 0.5), 99.5) / 100))

net <- tibble(iso3 = complete) |>
  left_join(select(countries, iso3, region), by = "iso3") |>
  mutate(logit = map(iso3, \(c) {
    o <- filter(net_obs, iso3 == c)
    tibble(year = YEARS, logit = fill_logit(o$year, o$logit, YEARS))
  })) |>
  unnest(logit) |>
  mutate(imputed = is.na(logit),
         logit = coalesce(logit, median(logit, na.rm = TRUE)), .by = c(region, year)) |>
  mutate(net = plogis(logit)) |>
  select(iso3, year, net, net_imputed = imputed)

# ---- apply the bias ----
truth <- truth |>
  left_join(net, by = c("iso3", "year")) |>
  left_join(select(countries, iso3, country), by = "iso3") |>
  mutate(age_factor = pmin(pmax((age_mid - AGE_ZERO) / (AGE_FULL - AGE_ZERO), 0), 1),
         coverage = age_factor * net,
         users_raw = round(pop * coverage, 2)) |>     # the web API stores the same values
  select(year, iso3, country, sex, age, pop, net, net_imputed, age_factor, coverage, users_raw) |>
  arrange(year, iso3, sex, age)

# ---- "previously scraped" dataset: what the Ads Manager returned ----
# Same rounding as web/api/lib.php signif2() (half away from zero) and the same floor.
signif2 <- function(x) {
  f <- 10^(floor(log10(x)) - 1)
  floor(x / f + 0.5) * f
}

by_age <- truth |>
  mutate(age = if_else(age %in% SCRAPE_AGES, age, "65+")) |>
  summarise(users = sum(users_raw), .by = c(year, iso3, country, sex, age))

scraped <- bind_rows(
  by_age |> mutate(gender = if_else(sex == "female", "f", "m")),
  by_age |> summarise(users = sum(users), .by = c(year, iso3, country, age)) |> mutate(gender = "all")
) |>
  mutate(interest = NA_character_,
         MAU = pmax(signif2(users), FLOOR),
         gender = factor(gender, c("f", "m", "all")),
         age = factor(age, SCRAPE_AGES)) |>
  arrange(year, iso3, gender, age) |>
  select(year, iso3, country, gender, interest, age, MAU)

# ---- covariates for students: WDI as published, 2010-2025 ----
cov <- countries |>
  filter(iso3 %in% complete) |>
  select(iso3, country, region, income_group, lat, lon) |>
  mutate(oecd = iso3 %in% OECD) |>
  cross_join(tibble(year = 2010:2025)) |>
  left_join(wdi |> pivot_wider(names_from = indicator, values_from = value), by = c("iso3", "year")) |>
  rename(pop_total = SP.POP.TOTL, internet_pct = IT.NET.USER.ZS, gdp_pc_ppp = NY.GDP.PCAP.PP.KD,
         urban_pct = SP.URB.TOTL.IN.ZS, life_exp = SP.DYN.LE00.IN, tertiary_enrol_pct = SE.TER.ENRR) |>
  mutate(across(c(internet_pct, urban_pct, life_exp, tertiary_enrol_pct), \(x) round(x, 1)),
         gdp_pc_ppp = round(gdp_pc_ppp))

# ---- validation set for students: true population (de-biased) of 10 random OECD countries ----
set.seed(2026)
VALIDATION <- sort(sample(intersect(OECD, complete), 10))
validation <- truth |>
  filter(iso3 %in% VALIDATION) |>
  mutate(gender = if_else(sex == "female", "f", "m"),
         age = factor(if_else(age %in% SCRAPE_AGES, age, "65+"), SCRAPE_AGES)) |>
  summarise(pop = sum(pop), .by = c(year, iso3, country, gender, age)) |>
  arrange(year, iso3, gender, age)

# ---- write ----
stu <- "data/students"
ins <- "data/instructor"
dir.create(stu, recursive = TRUE, showWarnings = FALSE)
dir.create(ins, recursive = TRUE, showWarnings = FALSE)

write_csv(scraped, file.path(stu, "connectly_scraped.csv"), na = "")
write_csv(cov, file.path(stu, "covariates.csv"))
write_csv(validation, file.path(stu, "validation.csv"))
write_csv(truth, file.path(ins, "ground_truth_and_bias.csv"))
write_json(list(truth = "World Bank population estimates and projections (source 40), by sex and 5-year age group",
                years = YEARS, coverage = "age_factor * net",
                age_factor = sprintf("(age - %d) / %d at the middle of the age group, 80+ at age %d",
                                     AGE_ZERO, AGE_FULL - AGE_ZERO, MEAN_AGE_80UP),
                net = "WDI internet users share; logit interpolation, trend extrapolation (last 5 obs, 0 to MAX_TREND per year)",
                noise = "none", gender_difference = "none",
                floor = FLOOR, rounding = "2 significant digits (half away from zero) of the requested sum",
                max_trend = MAX_TREND, validation = VALIDATION,
                internet_imputed = sort(unique(net$iso3[net$net_imputed]))),
           file.path(ins, "bias_parameters.json"), auto_unbox = TRUE, pretty = TRUE)

message(sprintf("%d countries, %d scraped rows (%d at the floor), coverage %.3f-%.2f",
                length(complete), nrow(scraped), sum(scraped$MAU == FLOOR),
                min(truth$coverage), max(truth$coverage)))
message("internet share imputed from region medians: ",
        paste(sort(unique(net$iso3[net$net_imputed])), collapse = ", "))
