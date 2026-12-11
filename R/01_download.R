# Download raw World Bank data needed for the debiasing exercise.
# Run from the project root (open debiasing.Rproj).
#
# Writes to data/raw/:
#   pop_age.csv     population by country, sex, 5-year age group 20-24 ... 75-79, 80+,
#                   2010-2026 (World Bank "Population estimates and projections", source 40:
#                   UN WPP estimates up to 2024, projections afterwards)
#   wdi_long.csv    covariates, long format (iso3, indicator, year, value), 2005-2025 (WDI)
#   countries.csv   country metadata (region, income group, capital lat/lon)

library(tidyverse)
library(jsonlite)

dir.create("data/raw", recursive = TRUE, showWarnings = FALSE)
API <- "https://api.worldbank.org/v2"

age_groups <- c("2024", "2529", "3034", "3539", "4044", "4549", "5054", "5559",
                "6064", "6569", "7074", "7579", "80UP")
pop_indicators <- paste0("SP.POP.", rep(age_groups, each = 2), ".", c("FE", "MA"))
wdi_indicators <- c(
  "SP.POP.TOTL",          # total population
  "IT.NET.USER.ZS",       # individuals using the internet (% of population)
  "NY.GDP.PCAP.PP.KD",    # GDP per capita, PPP (constant intl $)
  "SP.URB.TOTL.IN.ZS",    # urban population (%)
  "SP.DYN.LE00.IN",       # life expectancy at birth
  "SE.TER.ENRR"           # tertiary school enrolment (% gross)
)

get_wb <- function(path, ...) {
  query <- c(format = "json", per_page = 20000, ...)
  url <- paste0(API, path, "?", paste(names(query), query, sep = "=", collapse = "&"))
  res <- fromJSON(url, flatten = TRUE)
  stopifnot(res[[1]]$pages == 1)  # otherwise pagination would be needed
  as_tibble(res[[2]])
}

get_indicator <- function(ind, dates, source = 2) {
  message("downloading ", ind)
  get_wb(paste0("/country/all/indicator/", ind), date = dates, source = source) |>
    transmute(iso3 = countryiso3code, indicator = ind, year = as.integer(date), value)
}

pop <- map(pop_indicators, get_indicator, dates = "2010:2026", source = 40) |>
  list_rbind() |>
  mutate(sex = if_else(str_ends(indicator, "FE"), "female", "male"),
         age = str_sub(indicator, 8, 11),
         age = if_else(age == "80UP", "80+", paste0(str_sub(age, 1, 2), "-", str_sub(age, 3, 4)))) |>
  select(iso3, year, sex, age, pop = value)
write_csv(pop, "data/raw/pop_age.csv")

wdi <- map(wdi_indicators, get_indicator, dates = "2005:2025") |> list_rbind()
write_csv(wdi, "data/raw/wdi_long.csv")

countries <- get_wb("/country") |>
  transmute(iso3 = id, country = name, region = str_trim(region.value),
            income_group = incomeLevel.value, capital = capitalCity,
            lat = as.numeric(na_if(latitude, "")), lon = as.numeric(na_if(longitude, ""))) |>
  filter(region != "Aggregates")   # drop regional / income-group aggregates
write_csv(countries, "data/raw/countries.csv")
message(nrow(countries), " countries")
