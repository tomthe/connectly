# Export the Connectly data for the web API: web/api/data/connectly.json
# Run from the project root after 02_make_dataset.R.
#
# Per country x sex the API gets:
#   age    unrounded user counts (`users_raw` from 02, year 2026) in the age groups
#          20-24 ... 75-79, 80+. The API sums the requested cells, rounds the sum to 2
#          significant digits and floors it at 1,000, so a query for one country x gender x
#          age group reproduces the 2026 rows of connectly_scraped.csv exactly.
#   int    share of users interested in each topic (made up, see INTERESTS; the same in every
#          age group). The API combines several interests with OR, assuming independence:
#          1 - prod(1 - share).
#
# Interest share per country c and sex s:
#   base * fem_ratio^(+-1/2) * (gdp_pc_ppp / 20,000)^gdp_slope * exp(0.25 * z_csi), capped at 0.9

library(tidyverse)
library(jsonlite)

SEED <- 20261103
YEAR <- 2026
OUT <- "web/api/data"
AGE_BANDS <- c("20-24", "25-29", "30-34", "35-39", "40-44", "45-49", "50-54", "55-59",
               "60-64", "65-69", "70-74", "75-79", "80+")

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

truth <- read_csv("data/instructor/ground_truth_and_bias.csv", show_col_types = FALSE) |>
  filter(year == YEAR) |>
  mutate(age = factor(age, AGE_BANDS)) |>
  arrange(iso3, sex, age)

# latest GDP per capita for the interest shares
cov <- read_csv("data/students/covariates.csv", show_col_types = FALSE) |>
  filter(iso3 %in% truth$iso3, !is.na(gdp_pc_ppp)) |>
  slice_max(year, n = 1, by = iso3) |>
  select(iso3, gdp_pc_ppp)
countries <- read_csv("data/raw/countries.csv", show_col_types = FALSE) |>
  filter(iso3 %in% truth$iso3) |>
  left_join(cov, by = "iso3") |>
  mutate(gdp = replace_na(gdp_pc_ppp, median(gdp_pc_ppp, na.rm = TRUE)))

# one draw per country x sex x interest
set.seed(SEED)
interest_shares <- countries |>
  select(iso3, gdp) |>
  cross_join(tibble(sex = c("female", "male"))) |>
  cross_join(select(INTERESTS, id, base, fem_ratio, gdp_slope)) |>
  arrange(iso3, sex, id) |>
  mutate(share = base * fem_ratio^if_else(sex == "female", 0.5, -0.5) *
           (gdp / 20000)^gdp_slope * exp(0.25 * rnorm(n())),
         share = signif(pmin(share, 0.9), 6))

cells <- map(set_names(countries$iso3), \(c) {
  map(set_names(c("female", "male")), \(s) {
    a <- filter(truth, iso3 == c, sex == s)
    stopifnot(identical(as.character(a$age), AGE_BANDS))
    i <- filter(interest_shares, iso3 == c, sex == s)
    list(age = a$users_raw, int = as.list(set_names(i$share, i$id)))
  })
})

bands <- map(AGE_BANDS, \(b) {
  if (b == "80+") list(min = 80, max = NULL)
  else list(min = as.integer(str_sub(b, 1, 2)), max = as.integer(str_sub(b, 4, 5)))
})

out <- list(
  year = YEAR,
  floor = 1000,
  age_bands = bands,
  interests = select(INTERESTS, id, label, category),
  countries = countries |> select(iso3, name = country, region),
  cells = cells
)
dir.create(OUT, recursive = TRUE, showWarnings = FALSE)
f <- file.path(OUT, "connectly.json")
write_json(out, f, auto_unbox = TRUE, digits = NA, null = "null")
message(sprintf("-> %s (%.0f kB)", f, file.size(f) / 1024))
