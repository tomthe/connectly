# Build the ground truth, apply the artificial bias, write student/instructor files.
# Run from the project root.
#
# Story told to students: we scraped the (fictional) social network "Connectly" and counted
# user profiles per country and sex. For a few countries we know the true size of the
# group these users belong to (`true_count`). Students are NOT told what that group is.
# Hidden truth: World Bank population aged 50-69, 2024.
#
# Bias model (log scale), per country c and sex s; net = share of internet users (0-1):
#
#   log(users) = log(true_count) + log(base) + b_net * log(net)
#                + [female] * b_fem * log(net)           gender gap where internet use is low
#                + u_c       u_c  ~ N(0, sd_country)       country idiosyncrasy (both sexes)
#                + e_cs      e_cs ~ N(0, sd_noise)          noise
#   then: platform (almost) blocked in a few countries, rounded to 2 significant digits,
#         floor at 1,000 (the website shows "< 1,000").
#
# Three variants with the same random draws, only scaled differently:
#   easy   - internet only, little noise
#   medium - + gender gap, 2 blocked countries, moderate noise   (recommended)
#   hard   - + 4 blocked countries, more noise

library(tidyverse)
library(jsonlite)

SEED <- 20261102
YEAR <- 2024
FLOOR <- 1000

VARIANTS <- list(
  easy   = list(base = 0.7, b_net = 1.5, b_fem = 0,   sd_country = 0.05, sd_noise = 0.02,
                blocked = numeric(0)),
  medium = list(base = 0.7, b_net = 1.5, b_fem = 0.5, sd_country = 0.08, sd_noise = 0.03,
                blocked = c(CHN = 0.01, IRN = 0.02)),
  hard   = list(base = 0.7, b_net = 1.5, b_fem = 0.5, sd_country = 0.15, sd_noise = 0.05,
                blocked = c(CHN = 0.01, IRN = 0.02, PRK = 0.001, TKM = 0.01))
)

OECD <- c("AUS", "AUT", "BEL", "CAN", "CHL", "COL", "CRI", "CZE", "DNK", "EST", "FIN",
          "FRA", "DEU", "GRC", "HUN", "ISL", "IRL", "ISR", "ITA", "JPN", "KOR", "LVA",
          "LTU", "LUX", "MEX", "NLD", "NZL", "NOR", "POL", "PRT", "SVK", "SVN", "ESP",
          "SWE", "CHE", "TUR", "GBR", "USA")

countries <- read_csv("data/raw/countries.csv", show_col_types = FALSE)
wdi <- read_csv("data/raw/wdi_long.csv", show_col_types = FALSE) |>
  filter(iso3 %in% countries$iso3)

# ---- ground truth: population 50-69 by sex ----
truth <- wdi |>
  filter(year == YEAR, str_detect(indicator, "^SP\\.POP\\.\\d{4}\\.(FE|MA)$")) |>
  mutate(sex = if_else(str_ends(indicator, "FE"), "female", "male")) |>
  summarise(true_count = sum(value), .by = c(iso3, sex)) |>
  filter(true_count > 0) |>
  arrange(iso3, sex)

# ---- covariates: most recent value up to YEAR ----
latest <- wdi |>
  filter(year <= YEAR, !is.na(value), !str_detect(indicator, "^SP\\.POP\\.\\d")) |>
  slice_max(year, n = 1, by = c(iso3, indicator)) |>
  select(-year) |>
  pivot_wider(names_from = indicator, values_from = value) |>
  rename(pop_total = SP.POP.TOTL, internet_pct = IT.NET.USER.ZS, gdp_pc_ppp = NY.GDP.PCAP.PP.KD,
         urban_pct = SP.URB.TOTL.IN.ZS, life_exp = SP.DYN.LE00.IN, tertiary_enrol_pct = SE.TER.ENRR)

cov <- countries |>
  select(iso3, country, region, income_group, lat, lon) |>
  mutate(oecd = iso3 %in% OECD) |>
  left_join(latest, by = "iso3") |>
  filter(iso3 %in% truth$iso3) |>
  select(iso3, country, region, income_group, lat, lon, oecd, pop_total, internet_pct,
         gdp_pc_ppp, urban_pct, life_exp, tertiary_enrol_pct) |>
  mutate(across(c(internet_pct, urban_pct, life_exp, tertiary_enrol_pct), \(x) round(x, 1)),
         gdp_pc_ppp = round(gdp_pc_ppp))

# internal imputation of the internet share (students see the missing values)
imp <- cov |>
  mutate(logit_net = qlogis(pmin(pmax(internet_pct, 1), 99.5) / 100),
         log_gdp = log(gdp_pc_ppp),
         across(c(log_gdp, urban_pct, life_exp), \(x) replace_na(x, mean(x, na.rm = TRUE))))
imp_fit <- lm(logit_net ~ region + log_gdp + urban_pct + life_exp, data = imp)
net_true <- set_names(plogis(coalesce(imp$logit_net, predict(imp_fit, imp))), cov$iso3)

# ---- random draws (shared by all variants) ----
set.seed(SEED)
z_country <- set_names(rnorm(nrow(cov)), cov$iso3)
z_noise <- rnorm(nrow(truth))

val1 <- sample(intersect(OECD, cov$iso3), round(0.25 * length(intersect(OECD, cov$iso3))))
val2 <- cov |>
  filter(!iso3 %in% val1) |>
  slice_sample(prop = 0.2, by = region) |>
  pull(iso3) |>
  union(val1) |>
  sort()

# ---- apply the bias ----
make_variant <- function(name, p) {
  d <- truth |>
    left_join(select(cov, iso3, country), by = "iso3") |>
    mutate(
      net = net_true[iso3],
      u_country = p$sd_country * z_country[iso3],
      e_noise = p$sd_noise * z_noise,
      log_coverage = log(p$base) + p$b_net * log(net) +
        (sex == "female") * p$b_fem * log(net) + u_country + e_noise,
      blocked = iso3 %in% names(p$blocked),
      log_coverage = if_else(blocked, log(p$blocked[iso3]) + e_noise, log_coverage),
      coverage = exp(log_coverage),
      users_raw = true_count * coverage,
      floored = users_raw < FLOOR,
      users = pmax(signif(users_raw, 2), FLOOR)
    )

  stu <- file.path("data", name, "students")
  ins <- file.path("data", name, "instructor")
  dir.create(stu, recursive = TRUE, showWarnings = FALSE)
  dir.create(ins, recursive = TRUE, showWarnings = FALSE)

  write_csv(select(d, iso3, country, sex, users), file.path(stu, "connectly_users.csv"))
  write_csv(cov, file.path(stu, "covariates.csv"))
  write_csv(filter(d, iso3 %in% val1) |> select(iso3, country, sex, true_count),
            file.path(stu, "validation_round1.csv"))
  write_csv(filter(d, iso3 %in% val2) |> select(iso3, country, sex, true_count),
            file.path(stu, "validation_round2.csv"))

  write_csv(select(d, iso3, country, sex, true_count, users, users_raw, coverage, net,
                   u_country, e_noise, blocked, floored),
            file.path(ins, "ground_truth_and_bias.csv"))
  write_json(c(list(variant = name, seed = SEED, year = YEAR, truth = "WB population aged 50-69",
                    floor = FLOOR, rounding = "2 significant digits"),
               p[c("base", "b_net", "b_fem", "sd_country", "sd_noise")],
               list(blocked = as.list(p$blocked), validation_round1 = sort(val1),
                    validation_round2 = val2,
                    imputed_internet = cov$iso3[is.na(cov$internet_pct)])),
             file.path(ins, "bias_parameters.json"), auto_unbox = TRUE, pretty = TRUE)

  message(sprintf("%-6s: %d rows, floored %d, coverage median %.2f (range %.3f-%.2f)",
                  name, nrow(d), sum(d$floored), median(d$coverage),
                  min(d$coverage), max(d$coverage)))
}

iwalk(VARIANTS, \(p, name) make_variant(name, p))
message("validation round 1 (", length(val1), "): ", paste(sort(val1), collapse = ", "))
message("validation round 2: ", length(val2), " countries")
