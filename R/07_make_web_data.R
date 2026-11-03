# Export the Connectly data for the web API: web/api/data/connectly_<variant>.json
# Run from the project root after 02_make_dataset.R.
#
# Per country x sex the API gets:
#   users  unrounded user count (`users_raw` from 02). The API rounds the *aggregate* of a
#          request to 2 significant digits and floors it at 1,000, so a single country x sex
#          query reproduces connectly_users.csv exactly.
#   age    shares of the age groups 50-54 ... 65-69 (WDI population shares: no extra bias by age)
#   int    share of users interested in each topic (made up, see INTERESTS). The API combines
#          several interests with OR, assuming independence: 1 - prod(1 - share).
#
# Interest share per country c and sex s:
#   base * fem_ratio^(+-1/2) * (gdp_pc_ppp / 20,000)^gdp_slope * exp(0.25 * z_csi), capped at 0.9

library(tidyverse)
library(jsonlite)

SEED <- 20261103
YEAR <- 2024
OUT <- "web/api/data"
AGE_BANDS <- c("5054", "5559", "6064", "6569")

INTERESTS <- tribble(
  ~id,             ~label,                              ~category,          ~base,  ~fem_ratio, ~gdp_slope,
  "grandchildren", "Grandchildren (showing photos of)", "Family",           0.45,   1.3,        -0.10,
  "gardening",     "Gardening",                         "Home & garden",    0.30,   1.2,         0.05,
  "weather",       "The weather (discussing it)",       "Home & garden",    0.35,   1.0,         0.00,
  "cars",          "Cars & motoring",                   "Hobbies",          0.22,   0.4,         0.15,
  "crosswords",    "Crosswords & sudoku",               "Hobbies",          0.20,   1.1,         0.20,
  "knitting",      "Knitting & crochet",                "Hobbies",          0.07,   8.0,         0.10,
  "birdwatching",  "Birdwatching",                      "Hobbies",          0.05,   1.0,         0.30,
  "classic_rock",  "Classic rock",                      "Music & dance",    0.14,   0.7,         0.30,
  "ballroom",      "Ballroom dancing",                  "Music & dance",    0.03,   1.6,         0.20,
  "golf",          "Golf",                              "Sport",            0.04,   0.35,        0.70,
  "pickleball",    "Pickleball",                        "Sport",            0.015,  1.0,         0.90,
  "cruises",       "Cruises",                           "Travel & food",    0.08,   1.2,         0.60,
  "early_dinner",  "Early-bird dinner specials",        "Travel & food",    0.15,   1.0,         0.30,
  "retirement",    "Retirement planning",               "Money & tech",     0.18,   0.9,         0.40,
  "tech_help",     "Technology (mostly asking for help)", "Money & tech",   0.10,   0.6,         0.30,
  "demography",    "Demography",                        "Science",          0.0006, 1.0,         0.50
)

cov <- read_csv("data/medium/students/covariates.csv", show_col_types = FALSE) |>
  mutate(gdp = replace_na(gdp_pc_ppp, median(gdp_pc_ppp, na.rm = TRUE)))

age <- read_csv("data/raw/wdi_long.csv", show_col_types = FALSE) |>
  filter(year == YEAR, iso3 %in% cov$iso3,
         str_detect(indicator, str_c("^SP\\.POP\\.(", str_c(AGE_BANDS, collapse = "|"), ")\\.(FE|MA)$"))) |>
  mutate(sex = if_else(str_ends(indicator, "FE"), "female", "male"),
         band = factor(str_sub(indicator, 8, 11), levels = AGE_BANDS)) |>
  arrange(iso3, sex, band) |>
  mutate(share = value / sum(value), .by = c(iso3, sex))

# one draw per country x sex x interest, shared by all variants
set.seed(SEED)
interest_shares <- cov |>
  select(iso3, gdp) |>
  cross_join(tibble(sex = c("female", "male"))) |>
  cross_join(select(INTERESTS, id, base, fem_ratio, gdp_slope)) |>
  arrange(iso3, sex, id) |>
  mutate(share = base * fem_ratio^if_else(sex == "female", 0.5, -0.5) *
           (gdp / 20000)^gdp_slope * exp(0.25 * rnorm(n())),
         share = signif(pmin(share, 0.9), 6))

dir.create(OUT, recursive = TRUE, showWarnings = FALSE)

export_variant <- function(variant) {
  d <- read_csv(file.path("data", variant, "instructor", "ground_truth_and_bias.csv"),
                show_col_types = FALSE)

  cells <- map(set_names(unique(d$iso3)), \(c) {
    map(set_names(c("female", "male")), \(s) {
      users <- d$users_raw[d$iso3 == c & d$sex == s]
      if (length(users) == 0) return(NULL)
      a <- filter(age, iso3 == c, sex == s)
      i <- filter(interest_shares, iso3 == c, sex == s)
      list(users = round(users, 2),
           age = if (nrow(a) == length(AGE_BANDS)) signif(a$share, 6) else rep(0.25, 4),
           int = as.list(set_names(i$share, i$id)))
    }) |> compact()
  })

  out <- list(
    variant = variant,
    year = YEAR,
    floor = 1000,
    age_bands = list(list(min = 50, max = 54), list(min = 55, max = 59),
                     list(min = 60, max = 64), list(min = 65, max = 69)),
    interests = select(INTERESTS, id, label, category),
    countries = cov |> filter(iso3 %in% d$iso3) |> select(iso3, name = country, region),
    cells = cells
  )
  f <- file.path(OUT, str_c("connectly_", variant, ".json"))
  write_json(out, f, auto_unbox = TRUE, digits = NA)
  message(sprintf("%-6s -> %s (%.0f kB)", variant, f, file.size(f) / 1024))
}

walk(c("easy", "medium", "hard"), export_variant)

# how small do the interest audiences get? (medium, per country x sex, before the floor)
read_csv("data/medium/instructor/ground_truth_and_bias.csv", show_col_types = FALSE) |>
  select(iso3, sex, users_raw) |>
  inner_join(interest_shares, by = c("iso3", "sex")) |>
  summarise(median_audience = median(users_raw * share),
            below_floor = mean(users_raw * share < 1000), .by = id) |>
  print(n = Inf)
