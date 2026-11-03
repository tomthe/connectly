# Build the ground truth, apply the artificial bias, write student/instructor files.
# Run from the smd/ project root, after 01_download.R and 01b_extract_smd.R.
#
# Story told to students: we scraped the (fictional) academic social network "AcademiNet":
#   * profiles of researchers per country of affiliation and sex   -> estimate the number of researchers
#   * profiles whose affiliation moved to another country in 2022 -> estimate migration flows
# For a few countries we know the true numbers ("official source").
# Hidden truth: Scholarly Migration Database (SMD 2.1, OpenAlex), 2022.
#
# Bias model for the researcher counts (log scale), country c, sex s;
# g = min(GDP per capita PPP / 60,000, 1)   ("the platform is used where research is well funded"):
#
#   log(profiles) = log(true) + log(base) + b_gdp * log(g)
#                   + [female] * b_fem * log(g)          gender gap in poorer countries
#                   + u_c       u_c  ~ N(0, sd_country)    country idiosyncrasy (both sexes)
#                   + e_cs      e_cs ~ N(0, sd_noise)      noise
#   then: platform (almost) blocked in a few countries, rounded to 2 significant digits,
#         floor at 10 (the website shows "< 10").
#
# Bias model for the moves from o to d (both sexes): a move is seen if the researcher has a
# profile and updates the affiliation (probability r):
#   moves ~ Poisson( true_moves * r * sqrt(c_o * c_d) * exp(e) ),   e ~ N(0, sd_noise)
#   c = country coverage (both sexes, incl. u_c and blocking).
#
# Three variants with the same random draws, only scaled differently:
#   easy   - GDP only, little noise
#   medium - + gender gap, 2 blocked countries, moderate noise   (recommended)
#   hard   - + 4 blocked countries, more noise

library(tidyverse)
library(jsonlite)

SEED <- 20261103
YEAR <- 2022
FLOOR <- 10
MIN_RESEARCHERS <- 500   # universe: countries with at least 500 researchers (both sexes)
MIN_MOVES <- 20          # universe of corridors: at least 20 true moves
GDP_SAT <- 60000         # coverage saturates above this GDP per capita

VARIANTS <- list(
  easy   = list(base = 0.6, b_gdp = 0.7, b_fem = 0,   sd_country = 0.05, sd_noise = 0.02,
                r_move = 0.8, blocked = numeric(0)),
  medium = list(base = 0.6, b_gdp = 0.7, b_fem = 0.4, sd_country = 0.08, sd_noise = 0.03,
                r_move = 0.8, blocked = c(CHN = 0.01, IRN = 0.02)),
  hard   = list(base = 0.6, b_gdp = 0.7, b_fem = 0.4, sd_country = 0.15, sd_noise = 0.05,
                r_move = 0.8, blocked = c(CHN = 0.01, IRN = 0.02, RUS = 0.05, BLR = 0.1))
)

OECD <- c("AUS", "AUT", "BEL", "CAN", "CHL", "COL", "CRI", "CZE", "DNK", "EST", "FIN",
          "FRA", "DEU", "GRC", "HUN", "ISL", "IRL", "ISR", "ITA", "JPN", "KOR", "LVA",
          "LTU", "LUX", "MEX", "NLD", "NZL", "NOR", "POL", "PRT", "SVK", "SVN", "ESP",
          "SWE", "CHE", "TUR", "GBR", "USA")

countries <- read_csv("data/raw/countries.csv", show_col_types = FALSE)
wdi <- read_csv("data/raw/wdi_long.csv", show_col_types = FALSE) |>
  filter(iso3 %in% countries$iso3)
smd_pop <- read_csv("data/raw/smd_population.csv", show_col_types = FALSE)
smd_flows <- read_csv("data/raw/smd_flows.csv", show_col_types = FALSE)

# ---- ground truth: researchers by sex (World Bank countries only; Taiwan etc. drop out) ----
universe <- smd_pop |>
  filter(iso3 %in% countries$iso3) |>
  summarise(total = sum(researchers), .by = iso3) |>
  filter(total >= MIN_RESEARCHERS) |>
  pull(iso3)

truth <- smd_pop |>
  filter(iso3 %in% universe) |>
  transmute(iso3, sex, true_count = round(researchers)) |>
  arrange(iso3, sex)

truth_flows <- smd_flows |>
  filter(from %in% universe, to %in% universe) |>
  transmute(from, to, true_moves = round(moves)) |>
  filter(true_moves >= MIN_MOVES) |>
  arrange(from, to)

# ---- covariates: most recent value up to YEAR ----
latest <- wdi |>
  filter(year <= YEAR, !is.na(value)) |>
  slice_max(year, n = 1, by = c(iso3, indicator)) |>
  select(-year) |>
  pivot_wider(names_from = indicator, values_from = value) |>
  rename(pop_total = SP.POP.TOTL, internet_pct = IT.NET.USER.ZS, gdp_pc_ppp = NY.GDP.PCAP.PP.KD,
         urban_pct = SP.URB.TOTL.IN.ZS, life_exp = SP.DYN.LE00.IN, tertiary_enrol_pct = SE.TER.ENRR,
         rd_exp_pct = GB.XPD.RSDV.GD.ZS, researchers_per_mio = SP.POP.SCIE.RD.P6)

cov <- countries |>
  filter(iso3 %in% universe) |>
  select(iso3, country, region, income_group, lat, lon) |>
  mutate(oecd = iso3 %in% OECD) |>
  left_join(latest, by = "iso3") |>
  select(iso3, country, region, income_group, lat, lon, oecd, pop_total, internet_pct,
         gdp_pc_ppp, urban_pct, life_exp, tertiary_enrol_pct, rd_exp_pct, researchers_per_mio) |>
  mutate(across(c(internet_pct, urban_pct, life_exp, tertiary_enrol_pct), \(x) round(x, 1)),
         rd_exp_pct = round(rd_exp_pct, 2),
         across(c(gdp_pc_ppp, researchers_per_mio), round))

# internal imputation of GDP (students see the missing values)
imp <- cov |>
  mutate(log_gdp = log(gdp_pc_ppp),
         across(c(internet_pct, urban_pct, life_exp), \(x) replace_na(x, mean(x, na.rm = TRUE))))
imp_fit <- lm(log_gdp ~ region + internet_pct + urban_pct + life_exp, data = imp)
gdp_true <- set_names(exp(coalesce(imp$log_gdp, predict(imp_fit, imp))), cov$iso3)
g_true <- pmin(gdp_true / GDP_SAT, 1)

# ---- random draws (shared by all variants) ----
set.seed(SEED)
z_country <- set_names(rnorm(nrow(cov)), cov$iso3)
z_noise <- rnorm(nrow(truth))
z_flow <- rnorm(nrow(truth_flows))
u_pois <- runif(nrow(truth_flows))   # Poisson draws by inversion -> comparable across variants

val1 <- sample(intersect(OECD, cov$iso3), round(0.25 * length(intersect(OECD, cov$iso3))))
val2 <- cov |>
  filter(!iso3 %in% val1) |>
  slice_sample(prop = 0.2, by = region) |>
  pull(iso3) |>
  union(val1) |>
  sort()

# ---- apply the bias ----
make_variant <- function(name, p) {
  log_c <- function(iso3, female) {   # systematic + country part of the log coverage
    lc <- log(p$base) + (p$b_gdp + female * p$b_fem) * log(g_true[iso3]) +
      p$sd_country * z_country[iso3]
    if_else(iso3 %in% names(p$blocked), log(p$blocked[iso3]), lc)
  }

  d <- truth |>
    left_join(select(cov, iso3, country), by = "iso3") |>
    mutate(
      g = g_true[iso3],
      u_country = p$sd_country * z_country[iso3],
      e_noise = p$sd_noise * z_noise,
      blocked = iso3 %in% names(p$blocked),
      coverage = exp(log_c(iso3, sex == "female") + e_noise),
      profiles_raw = true_count * coverage,
      floored = profiles_raw < FLOOR,
      profiles = pmax(signif(profiles_raw, 2), FLOOR)
    )

  # country coverage for both sexes (geometric mean of the two sexes, without row noise)
  c_country <- set_names(exp((log_c(cov$iso3, 0) + log_c(cov$iso3, 1)) / 2), cov$iso3)
  f <- truth_flows |>
    mutate(
      coverage = p$r_move * sqrt(c_country[from] * c_country[to]) * exp(p$sd_noise * z_flow),
      expected = true_moves * coverage,
      moves = qpois(u_pois, expected)
    )

  stu <- file.path("data", name, "students")
  ins <- file.path("data", name, "instructor")
  dir.create(stu, recursive = TRUE, showWarnings = FALSE)
  dir.create(ins, recursive = TRUE, showWarnings = FALSE)

  write_csv(select(d, iso3, country, sex, profiles), file.path(stu, "academinet_profiles.csv"))
  write_csv(select(f, from, to, moves), file.path(stu, "academinet_moves.csv"))
  write_csv(cov, file.path(stu, "covariates.csv"))
  for (r in 1:2) {
    v <- if (r == 1) val1 else val2
    write_csv(filter(d, iso3 %in% v) |> select(iso3, country, sex, true_count),
              file.path(stu, sprintf("validation_round%d.csv", r)))
    write_csv(filter(f, from %in% v | to %in% v) |> select(from, to, true_moves),
              file.path(stu, sprintf("validation_moves_round%d.csv", r)))
  }

  write_csv(select(d, iso3, country, sex, true_count, profiles, profiles_raw, coverage, g,
                   u_country, e_noise, blocked, floored),
            file.path(ins, "ground_truth_and_bias.csv"))
  write_csv(f, file.path(ins, "ground_truth_moves.csv"))
  write_json(c(list(variant = name, seed = SEED, year = YEAR,
                    truth = "SMD 2.1 (OpenAlex 2026-05): researchers and international moves",
                    min_researchers = MIN_RESEARCHERS, min_moves = MIN_MOVES, gdp_saturation = GDP_SAT,
                    floor = FLOOR, rounding = "2 significant digits"),
               p[c("base", "b_gdp", "b_fem", "sd_country", "sd_noise", "r_move")],
               list(blocked = as.list(p$blocked), validation_round1 = sort(val1),
                    validation_round2 = val2,
                    imputed_gdp = cov$iso3[is.na(cov$gdp_pc_ppp)])),
             file.path(ins, "bias_parameters.json"), auto_unbox = TRUE, pretty = TRUE)

  message(sprintf("%-6s: %d rows, floored %d, coverage median %.2f (range %.3f-%.2f); moves: %d corridors, %d zero",
                  name, nrow(d), sum(d$floored), median(d$coverage),
                  min(d$coverage), max(d$coverage), nrow(f), sum(f$moves == 0)))
}

iwalk(VARIANTS, \(p, name) make_variant(name, p))
message(length(universe), " countries, ", nrow(truth_flows), " corridors")
message("validation round 1 (", length(val1), "): ", paste(sort(val1), collapse = ", "))
message("validation round 2: ", length(val2), " countries")
