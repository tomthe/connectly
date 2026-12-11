# Introduction to the World Bank API 
# -- without the {WDI} or {wbstats} packages
#
# Result: data/wb_example.csv in long format
#   country | iso3 | year | variable | value
# for the years 2010, 2015, 2020, 2025.
#
# Note: the most recent year is often still missing (NA) for many indicators,
# because statistical offices report with a delay.

library(jsonlite)
library(dplyr)

# ---------------------------------------------------------------------------
# 1. Finding indicators
# ---------------------------------------------------------------------------
# Every World Bank series has a code, e.g. "SP.POP.TOTL" for total population.
# The easiest way to find codes is the website: search for a topic, open the
# indicator, and copy the code from the URL
# (e.g. https://data.worldbank.org/indicator/NY.GDP.MKTP.CD -> NY.GDP.MKTP.CD).

wb_search <- function() browseURL("https://data.worldbank.org/indicator")
wb_details <- function(code) browseURL(paste0("https://data.worldbank.org/indicator/", code))

# wb_search()                  # opens the indicator overview with a search box
# wb_details("SP.DYN.LE00.IN") # opens the page of one indicator

# ---------------------------------------------------------------------------
# 2. What we want
# ---------------------------------------------------------------------------
indicators <- c(
  population      = "SP.POP.TOTL",        # total population
  gdp             = "NY.GDP.MKTP.CD",     # GDP (current US$)
  gdp_pc_ppp      = "NY.GDP.PCAP.PP.KD",  # GDP per capita, PPP (constant 2021 intl $)
  life_expectancy = "SP.DYN.LE00.IN",     # life expectancy at birth (years)
  fertility       = "SP.DYN.TFRT.IN",     # total fertility rate (births per woman)
  urban_share     = "SP.URB.TOTL.IN.ZS",  # urban population (% of total)
  internet_share  = "IT.NET.USER.ZS"      # individuals using the internet (%)
)
years <- c(2010, 2015, 2020, 2025)

# ---------------------------------------------------------------------------
# 3. One API call
# ---------------------------------------------------------------------------
# The URL pattern is
#   https://api.worldbank.org/v2/country/<countries>/indicator/<code>?<options>
# Try pasting this into your browser to see the raw answer:
#   https://api.worldbank.org/v2/country/DEU/indicator/SP.POP.TOTL?format=json&date=2010:2025
#
# The JSON answer is a list of two elements:
#   [[1]] metadata (page, number of pages, total number of rows, ...)
#   [[2]] the data itself, one row per country-year

API <- "https://api.worldbank.org/v2"

get_indicator <- function(code) {
  url <- paste0(API, "/country/all/indicator/", code,
                "?format=json&per_page=20000",  # large page size: no pagination needed
                "&date=", min(years), ":", max(years))
  message("downloading ", code)
  res <- fromJSON(url, flatten = TRUE)
  stopifnot(res[[1]]$pages == 1)  # otherwise we would have to loop over pages
  res[[2]]
}

raw <- get_indicator("SP.POP.TOTL")
str(raw)  # look at what comes back before cleaning it

# ---------------------------------------------------------------------------
# 4. Country list (to drop aggregates like "World" or "Euro area")
# ---------------------------------------------------------------------------
countries <- fromJSON(paste0(API, "/country?format=json&per_page=1000"), flatten = TRUE)[[2]] |>
  filter(region.value != "Aggregates") |>
  select(iso3 = id, country = name)

# ---------------------------------------------------------------------------
# 5. All indicators -> one long data set
# ---------------------------------------------------------------------------
wb <- lapply(names(indicators), function(var) {
  get_indicator(indicators[[var]]) |>
    transmute(iso3 = countryiso3code, year = as.integer(date), variable = var, value)
}) |>
  bind_rows() |>
  filter(year %in% years) |>
  inner_join(countries, by = "iso3") |>
  select(country, iso3, year, variable, value) |>
  arrange(country, variable, year)

head(wb, 12)
count(wb, variable, year, missing = is.na(value))  # how complete is the data?

dir.create("data", showWarnings = FALSE)
write.csv(wb, "data/wb_example.csv", row.names = FALSE)

# Wide format (one column per variable), if you prefer that:
# tidyr::pivot_wider(wb, names_from = variable, values_from = value)
