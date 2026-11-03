# Lecture figures for every variant (easy / medium / hard).
#   figures/<variant>/students/    may be shown in class
#   figures/<variant>/instructor/  reveal the bias
#   figures/compare_variants.png   helps to choose a variant
# Run from the project root.

library(tidyverse)
library(jsonlite)
source("R/plot_theme.R")

# candidate drivers of the bias, on a sensible scale
COVARIATES <- c(
  internet_pct = "internet users (%)",
  log10_gdp = "GDP per capita PPP (log10)",
  urban_pct = "urban population (%)",
  life_exp = "life expectancy",
  tertiary_enrol_pct = "tertiary enrolment (%)",
  abs_lat = "|latitude| of capital",
  log10_pop = "total population (log10)"
)

add_cov_cols <- function(d) {
  d |> mutate(log10_gdp = log10(gdp_pc_ppp), abs_lat = abs(lat), log10_pop = log10(pop_total))
}

# small multiples: y (log scale) against every candidate covariate, with correlation
covariate_panels <- function(d, y, ylab, title, subtitle = NULL) {
  long <- d |>
    add_cov_cols() |>
    select(iso3, country, sex, y = all_of(y), all_of(names(COVARIATES))) |>
    pivot_longer(all_of(names(COVARIATES)), names_to = "covariate", values_to = "x") |>
    filter(!is.na(x), !is.na(y)) |>
    mutate(covariate = factor(COVARIATES[covariate], levels = COVARIATES))
  r <- long |>
    summarise(r = cor(x, log(y)), .by = covariate) |>
    mutate(label = sprintf("r = %.2f", r))
  ggplot(long, aes(x, y)) +
    geom_point(aes(colour = sex), size = 1.4, alpha = 0.75) +
    geom_smooth(method = "lm", formula = y ~ x, se = FALSE, colour = GREY, linewidth = 0.7) +
    geom_text(data = r, aes(label = label), x = -Inf, y = Inf, hjust = -0.1, vjust = 1.3,
              size = 3, colour = INK2, inherit.aes = FALSE) +
    facet_wrap(~covariate, scales = "free_x", ncol = 4) +
    scale_y_log10() +
    scale_colour_manual(values = SEX_COLORS) +
    labs(x = NULL, y = ylab, colour = NULL, title = title, subtitle = subtitle)
}

make_figures <- function(variant) {
  stu <- file.path("data", variant, "students")
  ins <- file.path("data", variant, "instructor")
  fs <- file.path("figures", variant, "students")
  fi <- file.path("figures", variant, "instructor")
  dir.create(fs, recursive = TRUE, showWarnings = FALSE)
  dir.create(fi, recursive = TRUE, showWarnings = FALSE)

  users <- read_csv(file.path(stu, "connectly_users.csv"), show_col_types = FALSE)
  cov <- read_csv(file.path(stu, "covariates.csv"), show_col_types = FALSE)
  v1 <- read_csv(file.path(stu, "validation_round1.csv"), show_col_types = FALSE)
  v2 <- read_csv(file.path(stu, "validation_round2.csv"), show_col_types = FALSE)
  gt <- read_csv(file.path(ins, "ground_truth_and_bias.csv"), show_col_types = FALSE)
  params <- read_json(file.path(ins, "bias_parameters.json"))

  d <- users |>
    left_join(cov, by = c("iso3", "country")) |>
    mutate(users_per_pop = users / pop_total)
  with_truth <- function(v) {
    d |> inner_join(select(v, iso3, sex, true_count), by = c("iso3", "sex")) |>
      mutate(coverage = users / true_count)
  }
  m1 <- with_truth(v1)
  m2 <- with_truth(v2)

  # 01: the data itself
  top <- d |>
    summarise(users = sum(users), .by = country) |>
    slice_max(users, n = 20)
  p <- ggplot(top, aes(users / 1e6, fct_reorder(country, users))) +
    geom_col(fill = BLUE, width = 0.7) +
    labs(x = "Connectly users (millions)", y = NULL, title = "Scraped Connectly users: the 20 largest countries")
  save_fig(p, file.path(fs, "01_top20_users.png"), h = 5.5)

  # 02: users per total population vs internet (needs no ground truth)
  lab <- d |> filter(sex == "male", iso3 %in% c("CHN", "IRN", "TUV", "PRK", "JPN", "NGA", "IND"))
  p <- ggplot(d, aes(internet_pct, users_per_pop)) +
    geom_point(aes(colour = sex), size = 2, alpha = 0.8) +
    geom_text(data = lab, aes(label = country), hjust = -0.1, vjust = -0.4, size = 3, colour = INK2) +
    scale_y_log10() +
    scale_colour_manual(values = SEX_COLORS) +
    labs(x = "internet users (% of population)", y = "users / total population", colour = NULL,
         title = "Connectly users relative to population size")
  save_fig(p, file.path(fs, "02_users_per_capita_vs_internet.png"))

  # 03: female / male ratio
  fm <- users |>
    pivot_wider(names_from = sex, values_from = users) |>
    mutate(fm = female / male) |>
    left_join(cov, by = c("iso3", "country"))
  p <- ggplot(fm, aes(internet_pct, fm)) +
    geom_hline(yintercept = 1, colour = GREY, linetype = "dashed") +
    geom_point(colour = AQUA, size = 2) +
    labs(x = "internet users (% of population)", y = "female / male users",
         title = "Female / male ratio of Connectly users")
  save_fig(p, file.path(fs, "03_female_male_ratio.png"), h = 4.3)

  # 04-07: data vs validation
  vs_validation <- function(m, title, fname, labels) {
    lim <- range(c(m$users, m$true_count)) * c(0.5, 2)
    p <- ggplot(m, aes(true_count, users)) +
      geom_abline(colour = GREY, linetype = "dashed") +
      geom_point(aes(colour = sex), size = 2.2) +
      geom_text(data = filter(m, sex == "female", iso3 %in% labels), aes(label = country),
                hjust = 1.12, size = 3, colour = INK2) +
      scale_x_log10(limits = lim, labels = scales::label_number(scale_cut = scales::cut_short_scale())) +
      scale_y_log10(limits = lim, labels = scales::label_number(scale_cut = scales::cut_short_scale())) +
      scale_colour_manual(values = SEX_COLORS) +
      coord_equal() +
      labs(x = "validation: true count", y = "Connectly users", colour = NULL, title = title)
    save_fig(p, file.path(fs, fname), w = 6, h = 6)
  }
  vs_validation(m1, sprintf("Users vs validation, round 1 (%d countries)", n_distinct(m1$iso3)),
                "04_vs_validation_round1.png", unique(m1$iso3))
  vs_validation(m2, sprintf("Users vs validation, round 2 (%d countries)", n_distinct(m2$iso3)),
                "06_vs_validation_round2.png", c("CHN", "IRN", "IND", "USA", "NGA", "BRA", "DEU"))

  ratio_vs_internet <- function(m, title, fname) {
    p <- ggplot(m, aes(internet_pct, coverage)) +
      geom_point(aes(colour = sex), size = 2.2) +
      scale_y_log10() +
      scale_colour_manual(values = SEX_COLORS) +
      labs(x = "internet users (% of population)", y = "users / true count", colour = NULL, title = title)
    save_fig(p, file.path(fs, fname))
  }
  ratio_vs_internet(m1, "Round 1: users / true count vs internet use", "05_ratio_vs_internet_round1.png")
  ratio_vs_internet(m2, "Round 2: users / true count vs internet use", "07_ratio_vs_internet_round2.png")

  # 08-11: guessing the driver: all candidate covariates
  p <- covariate_panels(d, "users_per_pop", "users / total population",
                        "Which covariate drives the bias? (all countries, no validation data needed)",
                        "Grey: linear fit; r = correlation with log(users / total population)")
  save_fig(p, file.path(fs, "08_covariates_users_per_pop.png"), w = 11, h = 6)
  p <- covariate_panels(m1, "coverage", "users / true count", "Round 1: users / true count vs candidate covariates")
  save_fig(p, file.path(fs, "09_covariates_round1.png"), w = 11, h = 6)
  p <- covariate_panels(m2, "coverage", "users / true count", "Round 2: users / true count vs candidate covariates")
  save_fig(p, file.path(fs, "10_covariates_round2.png"), w = 11, h = 6)

  cat_long <- m2 |>
    select(country, sex, coverage, region, income_group) |>
    pivot_longer(c(region, income_group), names_to = "grouping", values_to = "group") |>
    mutate(group = fct_reorder(str_wrap(group, 28), coverage, median))
  p <- ggplot(cat_long, aes(coverage, group)) +
    geom_boxplot(outlier.shape = NA, colour = GREY, width = 0.6) +
    geom_point(aes(colour = sex), position = position_jitter(height = 0.15, seed = 1), size = 1.8, alpha = 0.8) +
    scale_x_log10() +
    scale_colour_manual(values = SEX_COLORS) +
    facet_wrap(~grouping, scales = "free_y", ncol = 1,
               labeller = as_labeller(c(income_group = "income group", region = "region"))) +
    labs(x = "users / true count", y = NULL, colour = NULL, title = "Round 2: users / true count by region and income group")
  save_fig(p, file.path(fs, "11_region_income_round2.png"), w = 8, h = 7)

  # I1: the generating bias
  curve <- expand_grid(net = seq(min(gt$net), 1, length.out = 200), sex = c("male", "female")) |>
    mutate(coverage = params$base * net^(params$b_net + (sex == "female") * params$b_fem))
  p <- ggplot(gt, aes(net, coverage, colour = sex)) +
    geom_point(size = 1.8, alpha = 0.8) +
    geom_line(data = curve, linewidth = 0.8) +
    geom_text(data = filter(gt, blocked | floored, sex == "male"), aes(label = country),
              hjust = -0.1, size = 3, colour = INK2) +
    scale_y_log10() +
    scale_colour_manual(values = SEX_COLORS) +
    labs(x = "internet share used by the generator (incl. imputed values)", y = "users / true count",
         colour = NULL, title = sprintf("Instructor view (%s): the generating bias", variant),
         subtitle = sprintf("coverage = %.2f * net^%.1f (women: extra net^%.1f); country SD %.2f, noise SD %.2f",
                            params$base, params$b_net, params$b_fem, params$sd_country, params$sd_noise))
  save_fig(p, file.path(fi, "I1_true_coverage.png"))
  gt |> mutate(variant = variant)
}

all_gt <- map(c("easy", "medium", "hard"), make_figures) |> list_rbind()

p <- all_gt |>
  mutate(variant = factor(variant, c("easy", "medium", "hard"))) |>
  ggplot(aes(net, coverage, colour = sex)) +
  geom_point(size = 1.3, alpha = 0.8) +
  scale_y_log10() +
  scale_colour_manual(values = SEX_COLORS) +
  facet_wrap(~variant) +
  labs(x = "internet share", y = "users / true count", colour = NULL,
       title = "The three variants: same bias structure, different noise and traps")
save_fig(p, "figures/compare_variants.png", w = 11, h = 4.2)
message("figures written")
