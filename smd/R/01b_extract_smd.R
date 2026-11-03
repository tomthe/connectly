# Extract the ground truth from the Scholarly Migration Database (SMD 2.1, OpenAlex 2026-05).
# Needs the arrow package and access to the SMD parquet files. Run from the smd/ project root.
#
# Writes to data/raw/ (country level, all fields, one year):
#   smd_population.csv   iso3, sex, researchers   (padded population of active researchers)
#   smd_flows.csv        from, to, moves          (international moves, both sexes)

library(tidyverse)
library(arrow)

SMD <- "G:/bib/OpenAlex_2026_05/smd2.1"
YEAR <- 2022   # later years are not yet complete (publication lag)

pop <- open_dataset(file.path(SMD, "population.parquet")) |>
  filter(geography_level == "country", year == YEAR, field_group == "all", gender %in% c("f", "m")) |>
  select(iso3 = country_code, gender, researchers = padded_population_of_researchers) |>
  collect() |>
  transmute(iso3, sex = if_else(gender == "f", "female", "male"), researchers) |>
  arrange(iso3, sex)
write_csv(pop, "data/raw/smd_population.csv")

flows <- open_dataset(file.path(SMD, "flows.parquet")) |>
  filter(geography_level == "country", year == YEAR, field_group == "all", gender == "all") |>
  select(from = migrationfrom, to = migrationto, moves = n_migrations) |>
  collect() |>
  filter(from != to) |>
  arrange(from, to)
write_csv(flows, "data/raw/smd_flows.csv")
message(nrow(pop), " population rows, ", nrow(flows), " flows")
