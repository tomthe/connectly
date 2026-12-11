# Practical: de-biasing a digital-trace dataset (R)

Instructor material. Open `debiasing.Rproj` (all scripts run from the project root; tidyverse + jsonlite).

A second version of the same exercise, with researchers and scholarly migration (SMD/OpenAlex) as the hidden
truth, is in [smd/](smd/README.md).

## Story told to students

We scraped the (fictional) social network **Connectly** and counted user profiles per country and sex.
For some countries we know the **true count** of the group these users belong to (from an "official source").
Task: estimate the true count for every country.

Students are **not** told what the group is. Hidden truth: World Bank population **aged 50–69, 2024**.
(Attentive students may find out from `true_count / pop_total` — worth a smile, not a problem.)

## Hidden bias (three variants, same structure, same random draws)

```
log(users) = log(true_count) + log(0.70) + 1.5 * log(net)     # coverage grows with internet use
           + [female] * b_fem * log(net)                      # gender gap where internet use is low
           + u_country + e_noise                              # idiosyncrasy + noise
then: blocked countries, rounding to 2 significant digits, display floor "< 1,000" -> 1000
```

| variant | gender gap `b_fem` | country SD | noise SD | blocked (coverage) |
|---|---|---|---|---|
| easy | 0 | 0.05 | 0.02 | none |
| **medium** (recommended) | 0.5 | 0.08 | 0.03 | CHN, IRN |
| hard | 0.5 | 0.15 | 0.05 | CHN, IRN, PRK, TKM |

`net` = internet-user share (WDI; 9 missing values imputed internally — students see them as missing).
The floor hits Tuvalu, Nauru, Marshall Islands, Vanuatu (women); Nauru's 1,000 exceeds its true count.
See [figures/compare_variants.png](figures/compare_variants.png) to choose. Parameters, seed and validation
lists: `data/<variant>/instructor/bias_parameters.json`; every bias component per row:
`data/<variant>/instructor/ground_truth_and_bias.csv`.

## Validation sets (identical in all variants)

* **Round 1:** 10 random OECD countries (25 % of OECD): AUT, EST, GBR, GRC, ISL, JPN, LTU, LUX, MEX, NOR — internet use 83–99 %,
  so the internet slope is hardly identified (extrapolation trap).
* **Round 2:** round 1 + a region-stratified random 20 % of all other countries → 49 countries.

## What to hand out

`data/<variant>/students/` (rename to `data/students/`) — **without `validation_round2.csv` until round 2** —
plus `R/04_task_students.R` and the figures in `figures/<variant>/students/`.

## Files

| file | content |
|---|---|
| `R/01_download.R` | downloads WDI data to `data/raw/` (re-running may pick up revised WDI values) |
| `R/02_make_dataset.R` | ground truth + bias → `data/{easy,medium,hard}/{students,instructor}/` |
| `R/03_figures.R` | figures for every variant + `figures/compare_variants.png` |
| `R/04_task_students.R` | student hand-out: story, first plots, discussion questions, scoring function, task, hints (at the bottom) |
| `R/05_debiasing_solution.R` | worked solution with reasoning and dead ends; set `VARIANT` at the top; section 6 = reveal |
| `R/06_score_submissions.R` | `Rscript R/06_score_submissions.R medium submissions/*.csv` → leaderboard |
| `R/plot_theme.R` | colours, ggplot theme, `save_fig()` |

### Figures (`figures/<variant>/students/`)

| | |
|---|---|
| 01 | top 20 countries by users |
| 02 | users / total population vs internet use (no ground truth needed) |
| 03 | female / male ratio vs internet use |
| 04, 05 | users vs round-1 validation; users / true count vs internet (round 1) |
| 06, 07 | same for round 2 |
| 08 | **guessing the driver:** users / total population vs 7 candidate covariates, with correlations |
| 09, 10 | users / true count vs the 7 covariates, round 1 and round 2 |
| 11 | users / true count by region and income group (round 2) |

`figures/<variant>/instructor/I1_true_coverage.png` shows the generating curves (the reveal).

## Suggested session (~3 h)

1. **Lecture (20 min)**: the scraped data, figures 01–03 and 08. "Some biases are systematic, some are noise."
2. **Discussion (10 min)**: can we use this at all? Figures 04–05, 09: data vs round-1 validation.
3. **Round 1 (45 min)**: de-bias with 10 OECD countries; release hints one by one.
4. **Round 2 (45 min)**: hand out round 2 (figures 06, 07, 10, 11). Cross-validate by country.
5. **Reveal (30 min)**: score submissions, show `I1_true_coverage.png` and section 6 of the solution.

## Results of the worked solution

Mean absolute log error against the full truth (0.07 ≈ 7 % typical error), all 434 rows:

| method | easy | medium | hard |
|---|---|---|---|
| raw users | 1.02 | 1.16 | 1.20 |
| one global factor, round 1 | 0.57 | 0.70 | 0.74 |
| internet regression, round 1 | 0.16 | 0.29 | 0.48 |
| fixed slope b = 1, round 1 (prior assumption) | 0.20 | 0.34 | 0.39 |
| internet + sex, round 2 | 0.06 | 0.12 | 0.22 |
| … flagged rows → demographic model | 0.05 | 0.08 | 0.14 |
| demographic model only (ignores Connectly) | 0.21 | 0.21 | 0.21 |
| precision-weighted combination | 0.05 | **0.07** | 0.12 |

In *medium*, round 2 recovers the true parameters almost exactly (0.70 · net^1.49, women net^1.99);
90 % intervals cover 92 %. Worth discussing:
* In round 1 the free slope beats the "b = 1" assumption in easy/medium but not in hard — with 10 countries, luck decides.
* Outlier detection is done per country (both sexes together) and only flags countries far *below* expectation
  (robust z < −6) plus the display floor. It finds CHN, IRN (and PRK in *hard*); Turkmenistan in *hard* (z ≈ −3.5)
  stays undetected. Gulf states (UAE, Qatar, Oman, Saudi Arabia) sit at z ≈ −3 to −4: their target group is a small
  share of a population dominated by young male labour migrants — demography, not platform bias. A naive |z| > 3.5
  rule flags them as false positives and makes the final estimates worse; good to discuss.
