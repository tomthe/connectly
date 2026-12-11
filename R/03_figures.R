# Instructor figures: the hidden coverage of Connectly (the reveal).
# Run from the project root after 02_make_dataset.R. Writes to figures/.

library(tidyverse)
source("R/plot_theme.R")
dir.create("figures", showWarnings = FALSE)

truth <- read_csv("data/instructor/ground_truth_and_bias.csv", show_col_types = FALSE)
scraped <- read_csv("data/students/connectly_scraped.csv", show_col_types = FALSE)

# 1. MAU / population by age group: the linear age gradient, scaled by internet use
d <- scraped |>
  filter(gender != "all", year == 2026) |>
  mutate(sex = if_else(gender == "f", "female", "male")) |>
  left_join(truth |>
              mutate(age = if_else(age %in% unique(scraped$age), age, "65+")) |>
              summarise(pop = sum(pop), net = first(net), .by = c(year, iso3, sex, age)),
            by = c("year", "iso3", "sex", "age")) |>
  filter(MAU > 1000)

p1 <- ggplot(d, aes(age, MAU / pop, colour = net)) +
  geom_jitter(width = 0.2, height = 0, alpha = 0.6, size = 1) +
  scale_colour_viridis_c(labels = scales::percent, name = "internet use") +
  scale_y_continuous(labels = scales::percent) +
  labs(title = "Connectly users per population, 2026",
       subtitle = "coverage = (age - 20) / 80 x internet share; cells at the 1,000 floor left out",
       x = "age group", y = "MAU / population")
save_fig(p1, "figures/I1_coverage_by_age.png")

# 2. MAU / (population x age factor) against internet use: the 1:1 line, every year
p2 <- truth |>
  mutate(age = if_else(age %in% unique(scraped$age), age, "65+")) |>
  summarise(af = sum(pop * age_factor) / sum(pop), pop = sum(pop), net = first(net),
            .by = c(year, iso3, sex, age)) |>
  mutate(gender = if_else(sex == "female", "f", "m")) |>
  inner_join(scraped, by = c("year", "iso3", "gender", "age")) |>
  filter(MAU > 1000) |>
  ggplot(aes(net, MAU / (pop * af))) +
  geom_abline(linetype = "dashed", colour = GREY) +
  geom_point(alpha = 0.3, size = 0.8, colour = BLUE) +
  facet_wrap(~year) +
  scale_x_continuous(labels = scales::percent) +
  scale_y_continuous(labels = scales::percent) +
  labs(title = "After removing the age gradient, coverage = internet share",
       subtitle = "only rounding (2 significant digits) is left", x = "internet use", y = "MAU / (population x age factor)")
save_fig(p2, "figures/I2_coverage_vs_internet.png", w = 8, h = 6)
