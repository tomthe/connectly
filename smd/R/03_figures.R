# Lecture figures for every variant (easy / medium / hard).
#   figures/<variant>/students/    may be shown in class
#   figures/<variant>/instructor/  reveal the bias
#   figures/compare_variants.png   helps to choose a variant
# Run from the smd/ project root.

library(tidyverse)
library(jsonlite)
source("R/plot_theme.R")

# candidate drivers of the bias, on a sensible scale
COVARIATES <- c(
  log10_gdp = "GDP per capita PPP (log10)",
  internet_pct = "internet users (%)",
  urban_pct = "urban population (%)",
  life_exp = "life expectancy",
  tertiary_enrol_pct = "tertiary enrolment (%)",
  rd_exp_pct = "R&D expenditure (% GDP)",
  abs_lat = "|latitude| of capital",
  log10_pop = "total population (log10)"
)
short_num <- scales::label_number(scale_cut = scales::cut_short_scale())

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

  profiles <- read_csv(file.path(stu, "academinet_profiles.csv"), show_col_types = FALSE)
  moves <- read_csv(file.path(stu, "academinet_moves.csv"), show_col_types = FALSE)
  cov <- read_csv(file.path(stu, "covariates.csv"), show_col_types = FALSE)
  v1 <- read_csv(file.path(stu, "validation_round1.csv"), show_col_types = FALSE)
  v2 <- read_csv(file.path(stu, "validation_round2.csv"), show_col_types = FALSE)
  vm1 <- read_csv(file.path(stu, "validation_moves_round1.csv"), show_col_types = FALSE)
  gt <- read_csv(file.path(ins, "ground_truth_and_bias.csv"), show_col_types = FALSE)
  gm <- read_csv(file.path(ins, "ground_truth_moves.csv"), show_col_types = FALSE)
  params <- read_json(file.path(ins, "bias_parameters.json"))

  d <- profiles |>
    left_join(cov, by = c("iso3", "country")) |>
    mutate(unesco = researchers_per_mio * pop_total / 1e6 / 2,   # per sex, assuming 50:50
           profiles_per_unesco = profiles / unesco)
  with_truth <- function(v) {
    d |> inner_join(select(v, iso3, sex, true_count), by = c("iso3", "sex")) |>
      mutate(coverage = profiles / true_count)
  }
  m1 <- with_truth(v1)
  m2 <- with_truth(v2)

  # 01: the data itself
  top <- d |>
    summarise(profiles = sum(profiles), .by = country) |>
    slice_max(profiles, n = 20)
  p <- ggplot(top, aes(profiles / 1e3, fct_reorder(country, profiles))) +
    geom_col(fill = BLUE, width = 0.7) +
    labs(x = "AcademiNet profiles (thousands)", y = NULL,
         title = "Scraped AcademiNet profiles: the 20 largest countries")
  save_fig(p, file.path(fs, "01_top20_profiles.png"), h = 5.5)

  # 02: profiles vs another (incomplete) source: UNESCO researchers in R&D (needs no ground truth)
  lab <- d |> filter(sex == "male", iso3 %in% c("CHN", "IRN", "RUS", "USA", "IND", "DEU", "BRA", "NGA", "BLR"))
  p <- ggplot(filter(d, !is.na(unesco)), aes(unesco, profiles)) +
    geom_abline(colour = GREY, linetype = "dashed") +
    geom_point(aes(colour = sex), size = 2, alpha = 0.8) +
    geom_text(data = filter(lab, !is.na(unesco)), aes(label = country), hjust = 1.15, size = 3, colour = INK2) +
    scale_x_log10(labels = short_num) + scale_y_log10(labels = short_num) +
    scale_colour_manual(values = SEX_COLORS) +
    labs(x = "UNESCO: researchers in R&D (per million x population / 2)", y = "AcademiNet profiles",
         colour = NULL, title = "AcademiNet profiles vs official R&D statistics",
         subtitle = sprintf("%d of %d countries have a UNESCO value", n_distinct(d$iso3[!is.na(d$unesco)]),
                            n_distinct(d$iso3)))
  save_fig(p, file.path(fs, "02_profiles_vs_unesco.png"))

  # 03: female share of profiles
  fm <- profiles |>
    pivot_wider(names_from = sex, values_from = profiles) |>
    mutate(female_share = female / (female + male)) |>
    left_join(cov, by = c("iso3", "country"))
  p <- ggplot(fm, aes(gdp_pc_ppp, female_share)) +
    geom_point(colour = AQUA, size = 2) +
    scale_x_log10(labels = short_num) +
    labs(x = "GDP per capita PPP (log scale)", y = "female share of profiles",
         title = "Female share of AcademiNet profiles")
  save_fig(p, file.path(fs, "03_female_share.png"), h = 4.3)

  # 04-07: data vs validation
  vs_validation <- function(m, title, fname, labels) {
    lim <- range(c(m$profiles, m$true_count)) * c(0.5, 2)
    p <- ggplot(m, aes(true_count, profiles)) +
      geom_abline(colour = GREY, linetype = "dashed") +
      geom_point(aes(colour = sex), size = 2.2) +
      geom_text(data = filter(m, sex == "female", iso3 %in% labels), aes(label = country),
                hjust = 1.12, size = 3, colour = INK2) +
      scale_x_log10(limits = lim, labels = short_num) +
      scale_y_log10(limits = lim, labels = short_num) +
      scale_colour_manual(values = SEX_COLORS) +
      coord_equal() +
      labs(x = "validation: true number of researchers", y = "AcademiNet profiles", colour = NULL, title = title)
    save_fig(p, file.path(fs, fname), w = 6, h = 6)
  }
  vs_validation(m1, sprintf("Profiles vs validation, round 1 (%d countries)", n_distinct(m1$iso3)),
                "04_vs_validation_round1.png", unique(m1$iso3))
  vs_validation(m2, sprintf("Profiles vs validation, round 2 (%d countries)", n_distinct(m2$iso3)),
                "06_vs_validation_round2.png", c("USA", "IND", "BRA", "JPN", "KEN", "SOM", "YEM"))

  ratio_vs_gdp <- function(m, title, fname) {
    p <- ggplot(m, aes(gdp_pc_ppp, coverage)) +
      geom_point(aes(colour = sex), size = 2.2) +
      scale_x_log10(labels = short_num) + scale_y_log10() +
      scale_colour_manual(values = SEX_COLORS) +
      labs(x = "GDP per capita PPP (log scale)", y = "profiles / true count", colour = NULL, title = title)
    save_fig(p, file.path(fs, fname))
  }
  ratio_vs_gdp(m1, "Round 1: profiles / true count vs GDP", "05_ratio_vs_gdp_round1.png")
  ratio_vs_gdp(m2, "Round 2: profiles / true count vs GDP", "07_ratio_vs_gdp_round2.png")

  # 08-11: guessing the driver: all candidate covariates
  p <- covariate_panels(d, "profiles_per_unesco", "profiles / UNESCO researchers",
                        "Which covariate drives the bias? (no validation data needed, but UNESCO is incomplete)",
                        "Grey: linear fit; r = correlation with log(profiles / UNESCO researchers)")
  save_fig(p, file.path(fs, "08_covariates_profiles_per_unesco.png"), w = 11, h = 6)
  p <- covariate_panels(m1, "coverage", "profiles / true count", "Round 1: profiles / true count vs candidate covariates")
  save_fig(p, file.path(fs, "09_covariates_round1.png"), w = 11, h = 6)
  p <- covariate_panels(m2, "coverage", "profiles / true count", "Round 2: profiles / true count vs candidate covariates")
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
    labs(x = "profiles / true count", y = NULL, colour = NULL,
         title = "Round 2: profiles / true count by region and income group")
  save_fig(p, file.path(fs, "11_region_income_round2.png"), w = 8, h = 7)

  # 12-13: moves
  mv <- moves |> inner_join(vm1, by = c("from", "to"))
  p <- ggplot(mv, aes(true_moves, moves + 0.5)) +
    geom_abline(colour = GREY, linetype = "dashed") +
    geom_point(colour = BLUE, size = 1.6, alpha = 0.6) +
    scale_x_log10(labels = short_num) + scale_y_log10(labels = short_num) +
    labs(x = "validation: true moves", y = "AcademiNet moves + 0.5",
         title = sprintf("Moves vs validation, round 1 (%d corridors from or to a round-1 country)", nrow(mv)))
  save_fig(p, file.path(fs, "12_moves_vs_validation_round1.png"), w = 7, h = 5.5)

  # coverage of a corridor vs GDP of the partner (the end that is NOT a round-1 country)
  v1c <- unique(v1$iso3)
  partner <- mv |>
    filter(xor(from %in% v1c, to %in% v1c)) |>
    mutate(partner = if_else(from %in% v1c, to, from),
           direction = if_else(from %in% v1c, "to partner", "from partner")) |>
    left_join(select(cov, iso3, gdp_pc_ppp), by = c(partner = "iso3"))
  p <- ggplot(partner, aes(gdp_pc_ppp, (moves + 0.5) / true_moves)) +
    geom_point(aes(colour = direction), size = 1.6, alpha = 0.7) +
    scale_x_log10(labels = short_num) + scale_y_log10() +
    scale_colour_manual(values = c("to partner" = AQUA, "from partner" = ORANGE)) +
    labs(x = "GDP per capita PPP of the partner country (log scale)", y = "(moves + 0.5) / true moves",
         colour = NULL, title = "Round 1: corridor coverage vs the partner country's GDP",
         subtitle = "Each corridor connects a round-1 country with another country (the partner)")
  save_fig(p, file.path(fs, "13_moves_coverage_vs_partner_gdp.png"))

  # I1: the generating bias
  gmin <- min(gt$g)
  curve <- expand_grid(gdp = exp(seq(log(gmin * 60000), log(130000), length.out = 200)),
                       sex = c("male", "female")) |>
    mutate(coverage = params$base * pmin(gdp / 60000, 1)^(params$b_gdp + (sex == "female") * params$b_fem))
  gtp <- gt |> mutate(gdp = g * 60000) |>
    left_join(select(cov, iso3, gdp_pc_ppp), by = "iso3") |>
    mutate(gdp = if_else(g < 1, gdp, gdp_pc_ppp))   # above saturation: show the real GDP
  p <- ggplot(gtp, aes(gdp, coverage, colour = sex)) +
    geom_point(size = 1.8, alpha = 0.8) +
    geom_line(data = curve, linewidth = 0.8) +
    geom_text(data = filter(gtp, blocked | floored, sex == "male"), aes(label = country),
              hjust = -0.1, size = 3, colour = INK2) +
    scale_x_log10(labels = short_num) + scale_y_log10() +
    scale_colour_manual(values = SEX_COLORS) +
    labs(x = "GDP per capita used by the generator (incl. imputed values)", y = "profiles / true count",
         colour = NULL, title = sprintf("Instructor view (%s): the generating bias", variant),
         subtitle = sprintf("coverage = %.2f * min(GDP/60k, 1)^%.1f (women: extra ^%.1f); country SD %.2f, noise SD %.2f",
                            params$base, params$b_gdp, params$b_fem, params$sd_country, params$sd_noise))
  save_fig(p, file.path(fi, "I1_true_coverage.png"))

  p <- ggplot(gm, aes(coverage, (moves + 0.5) / true_moves)) +
    geom_abline(colour = GREY, linetype = "dashed") +
    geom_point(aes(size = true_moves), colour = BLUE, alpha = 0.4) +
    scale_x_log10() + scale_y_log10() +
    scale_size_area(max_size = 4) +
    labs(x = sprintf("generating coverage of the corridor = %.1f * sqrt(c_from * c_to)", params$r_move),
         y = "(moves + 0.5) / true moves", size = "true moves",
         title = sprintf("Instructor view (%s): moves = Poisson(true moves x coverage)", variant))
  save_fig(p, file.path(fi, "I2_moves_coverage.png"))
  gt |> mutate(variant = variant)
}

all_gt <- map(c("easy", "medium", "hard"), make_figures) |> list_rbind()

p <- all_gt |>
  mutate(variant = factor(variant, c("easy", "medium", "hard"))) |>
  ggplot(aes(g * 60000, coverage, colour = sex)) +
  geom_point(size = 1.3, alpha = 0.8) +
  scale_x_log10(labels = short_num) + scale_y_log10() +
  scale_colour_manual(values = SEX_COLORS) +
  facet_wrap(~variant) +
  labs(x = "GDP per capita (capped at 60k)", y = "profiles / true count", colour = NULL,
       title = "The three variants: same bias structure, different noise and traps")
save_fig(p, "figures/compare_variants.png", w = 11, h = 4.2)
message("figures written")
