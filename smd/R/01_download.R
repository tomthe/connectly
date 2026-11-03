# Download raw World Bank data (WDI): covariates and the drivers of the artificial bias.
# Run from the smd/ project root (open smd.Rproj).
#
# Writes to data/raw/:
#   wdi_long.csv    indicator values, long format (iso3, indicator, year, value)
#   countries.csv   country metadata (region, income group, capital lat/lon)

library(tidyverse)
library(jsonlite)

dir.create("data/raw", recursive = TRUE, showWarnings = FALSE)
API <- "https://api.worldbank.org/v2"

indicators <- c(
  "SP.POP.TOTL",          # total population
  "IT.NET.USER.ZS",       # individuals using the internet (% of population)
  "NY.GDP.PCAP.PP.KD",    # GDP per capita, PPP (constant intl $)
  "SP.URB.TOTL.IN.ZS",    # urban population (%)
  "SP.DYN.LE00.IN",       # life expectancy at birth
  "SE.TER.ENRR",          # tertiary school enrolment (% gross)
  "GB.XPD.RSDV.GD.ZS",    # R&D expenditure (% of GDP)
  "SP.POP.SCIE.RD.P6"     # researchers in R&D (per million people), UNESCO
)

get_wb <- function(path, ...) {
  query <- c(format = "json", per_page = 20000, ...)
  url <- paste0(API, path, "?", paste(names(query), query, sep = "=", collapse = "&"))
  res <- fromJSON(url, flatten = TRUE)
  stopifnot(res[[1]]$pages == 1)  # otherwise pagination would be needed
  as_tibble(res[[2]])
}

wdi <- map(indicators, \(ind) {
  message("downloading ", ind)
  get_wb(paste0("/country/all/indicator/", ind), date = "2012:2024") |>
    transmute(iso3 = countryiso3code, indicator = ind, year = as.integer(date), value)
}) |> list_rbind()
write_csv(wdi, "data/raw/wdi_long.csv")

countries <- get_wb("/country") |>
  transmute(iso3 = id, country = name, region = str_trim(region.value),
            income_group = incomeLevel.value, capital = capitalCity,
            lat = as.numeric(na_if(latitude, "")), lon = as.numeric(na_if(longitude, ""))) |>
  filter(region != "Aggregates")   # drop regional / income-group aggregates
write_csv(countries, "data/raw/countries.csv")
message(nrow(countries), " countries")
