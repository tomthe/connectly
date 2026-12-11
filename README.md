# Practical: de-biasing a digital-trace dataset (R)

Instructor material. Open `debiasing.Rproj` (all scripts run from the project root; tidyverse + jsonlite).

A second version of the same exercise, with researchers and scholarly migration (SMD/OpenAlex) as the hidden
truth, is in [smd/](smd/README.md). The previous version of this exercise (population 50–69, three bias
variants, validation rounds) is in `_archive_50plus/`.

## Story told to students

The (fictional) social network **Connectly** has an Ads Manager that shows the reachable audience
(monthly active users, MAU) for any country × gender × age group. In class we scrape the current numbers
(country × 5-year age group 20–24 … 60–64, 65+; the scrapers are written during class, see [WEBSITE.md](WEBSITE.md)).
In addition, students get a dataset "I scraped previously" for 2010, 2015, 2020 and 2026.
Task: use the Connectly numbers to estimate population counts (and their change) — they are not the population.

## Hidden truth and bias

Truth: World Bank population by country, sex and 5-year age group (source 40 "Population estimates and
projections" = UN WPP; 2026 is the WPP projection). Everybody aged 20+ can be on Connectly.

```
coverage = age_factor × net                   no noise, no gender difference, same rule every year
age_factor = (age − 20) / 80                  linear: 0 % at exact age 20, 100 % at age 100,
                                              at the middle of the age group (20–24 → 3.1 %, 60–64 → 53 %);
                                              80+ at an assumed mean age of 85 → 81 %
net = internet-user share (WDI)               gaps interpolated on the logit scale; after the last
                                              observation (2026!) a trend of the last 5 observations,
                                              0 to 0.3 logit points per year
MAU = sum of pop × coverage over the requested cells, rounded to 2 significant digits, floored at 1,000
```

So the 65+ group mixes 65–69 … 80+ (its coverage depends on the age structure within 65+), "all" ≠ f + m
after rounding, and small cells (young age groups, small countries) sit at the 1,000 floor.
Internet shares for 8 territories without WDI data (ASM, CHI, IMN, MAF, MNP, PRK, SXM, TCA) are region
medians. Students see WDI as published (2010–2025, so no internet value for 2026).
Greenland has no age data and is not on Connectly (216 countries).

## Files

| file | content |
|---|---|
| `R/01_download.R` | downloads population by age (2010–2026) and WDI covariates to `data/raw/` |
| `R/02_make_dataset.R` | ground truth + bias → `data/students/`, `data/instructor/` |
| `R/03_figures.R` | instructor figures (the reveal) → `figures/` |
| `R/07_make_web_data.R` | 2026 users by country × sex × age group + interest shares → `web/api/data/connectly.json` |
| `R/plot_theme.R` | colours, ggplot theme, `save_fig()` |

### Data

| file | content |
|---|---|
| `data/students/connectly_scraped.csv` | **hand-out**: `year, iso3, country, gender (f, m, all), interest (empty), age (20-24 … 60-64, 65+), MAU`; 216 countries × 4 years × 3 × 10 = 25,920 rows, 4,617 at the floor (1000 = "< 1,000") |
| `data/students/covariates.csv` | country metadata + WDI per year 2010–2025: total population, internet %, GDP pc (PPP), urban %, life expectancy, tertiary enrolment |
| `data/instructor/ground_truth_and_bias.csv` | per year × country × sex × age group (incl. 65–69 … 80+): `pop`, `net`, `age_factor`, `coverage`, `users_raw` |
| `data/instructor/bias_parameters.json` | the rules above |

The 2026 rows of `connectly_scraped.csv` are exactly what the website returns today (checked for all 6,480 rows),
so students can verify their scraper against the old dataset.

### Figures (`figures/`)

| | |
|---|---|
| `I1_coverage_by_age.png` | MAU / population by age group, coloured by internet use (2026) |
| `I2_coverage_vs_internet.png` | MAU / (population × age factor) vs internet use: the 1:1 line in every year |

## Rebuild everything

```
Rscript R/01_download.R        # re-running may pick up revised World Bank values
Rscript R/02_make_dataset.R
Rscript R/03_figures.R
Rscript R/07_make_web_data.R   # then deploy web/ (see WEBSITE.md)
```
