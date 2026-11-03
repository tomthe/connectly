# Practical: de-biasing a digital-trace dataset — scholarly migration version (R)

Instructor material. This is the same exercise as in the parent folder, but with researchers and
their international moves instead of an age group. Open `smd.Rproj`; all scripts run from this `smd/`
folder (tidyverse + jsonlite; `arrow` only for `01b_extract_smd.R`).

## Story told to students

We scraped the (fictional) academic social network **AcademiNet**:
* the number of researcher **profiles** per country of affiliation and sex, and
* the profiles whose affiliation **moved** from one country to another in 2022.

For some countries we know the true numbers (from an "official source").
* Task A: estimate the number of researchers for every country and sex.
* Task B: estimate the number of moves for every corridor.

Hidden truth: **Scholarly Migration Database (SMD 2.1, OpenAlex 2026-05), 2022**, at country level and
for all fields. The researcher counts are SMD's padded population of active researchers. The moves are
SMD's international moves for both sexes together.

What is in the dataset:
* **Countries:** World Bank countries with at least 500 researchers, 150 in total. Taiwan is not in
  the World Bank list, so it drops out.
* **Corridors:** all pairs of these countries with at least 20 true moves, 1,751 in total.

## Hidden bias (three variants, same structure, same random draws)

```
g = min(GDP per capita PPP / 60,000, 1)                         # coverage levels off in rich countries
log(profiles) = log(true) + log(0.60) + 0.7 * log(g)           # coverage grows with GDP
              + [female] * b_fem * log(g)                       # gender gap in poorer countries
              + u_country + e_noise                             # idiosyncrasy + noise
then: blocked countries, rounding to 2 significant digits, display floor "< 10" -> 10

moves(o -> d) ~ Poisson( true_moves * 0.8 * sqrt(c_o * c_d) * exp(e) )
   c = country coverage (both sexes, incl. u_country and blocking); 0.8 = share who update their profile
```

| variant | gender gap `b_fem` | country SD | noise SD | blocked (coverage) |
|---|---|---|---|---|
| easy | 0 | 0.05 | 0.02 | none |
| **medium** (recommended) | 0.4 | 0.08 | 0.03 | CHN 0.01, IRN 0.02 |
| hard | 0.4 | 0.15 | 0.05 | + RUS 0.05, BLR 0.10 |

**GDP:** missing for 4 countries (CUB, PRK, VEN, YEM). The generator imputes these values internally;
students see them as missing.

**Floor:** in *medium*, 13 rows sit at the floor of 10. All of them are women in poor countries
(AFG, COD, MDG, NER, SOM, YEM, …).

**Moves:** 28 corridors have 0 scraped moves.

**Instructor files:**
* parameters, seed and validation lists: `data/<variant>/instructor/bias_parameters.json`;
* every bias component per row: `ground_truth_and_bias.csv` and `ground_truth_moves.csv`.

See [figures/compare_variants.png](figures/compare_variants.png) to choose a variant.

## Validation sets (identical in all variants)

* **Round 1:** 10 random OECD countries: BEL, COL, CRI, IRL, LUX, MEX, NLD, SVK, SVN, USA.
  * The stock validation covers GDP from 18k to 133k, and half of it sits in the flat part of the curve.
  * The validated corridors are the 445 corridors from or to these countries. Their partners span the
    whole GDP range, so the moves carry information that the stock validation lacks (see solution 2c).
* **Round 2:** round 1 plus a region-stratified random 20 % of all other countries, 36 countries in
  total, with 993 corridors.

## What to hand out

* `data/<variant>/students/` (rename to `data/students/`). **Do not include `validation_round2.csv` and
  `validation_moves_round2.csv` until round 2.**
* `R/04_task_students.R`.
* The figures in `figures/<variant>/students/`.

## Files

| file | content |
|---|---|
| `R/01_download.R` | downloads WDI covariates to `data/raw/`, including R&D spending and UNESCO researchers per million |
| `R/01b_extract_smd.R` | extracts 2022 country totals from the SMD parquet files (`G:/bib/OpenAlex_2026_05/smd2.1`) → `data/raw/smd_*.csv` |
| `R/02_make_dataset.R` | ground truth + bias → `data/{easy,medium,hard}/{students,instructor}/` |
| `R/03_figures.R` | figures for every variant + `figures/compare_variants.png` |
| `R/04_task_students.R` | student hand-out: story, first plots, discussion questions, scoring function, task, hints (at the bottom) |
| `R/05_debiasing_solution.R` | worked solution with reasoning and dead ends. Set `VARIANT` at the top. Part A covers researchers, part B covers moves, and section 8 is the reveal. |
| `R/06_score_submissions.R` | `Rscript R/06_score_submissions.R medium submissions/*.csv` → leaderboards (it detects researcher and move files from their columns) |
| `R/plot_theme.R` | colours, ggplot theme, `save_fig()` |

### Figures (`figures/<variant>/students/`)

| | |
|---|---|
| 01 | top 20 countries by profiles |
| 02 | profiles vs UNESCO researchers (another, incomplete official source; no ground truth needed) |
| 03 | female share of profiles vs GDP |
| 04, 05 | profiles vs round-1 validation; profiles / true count vs GDP (round 1) |
| 06, 07 | same for round 2 |
| 08 | **guessing the driver:** profiles / UNESCO researchers vs 8 candidate covariates, with correlations |
| 09, 10 | profiles / true count vs the 8 covariates, round 1 and round 2 |
| 11 | profiles / true count by region and income group (round 2) |
| 12 | scraped vs true moves, round-1 corridors |
| 13 | corridor coverage vs the partner country's GDP (round 1): the moves reach poorer countries |

Instructor figures in `figures/<variant>/instructor/`:
* `I1_true_coverage.png`: the generating curves.
* `I2_moves_coverage.png`: corridor coverage and Poisson noise.

## Suggested session (~3 h)

1. **Lecture (20 min):** the scraped data, figures 01–03 and 08. "Some biases are systematic, some are noise."
2. **Discussion (10 min):** can we use this at all? Figures 04, 05, 09, 12, 13: the data vs the
   round-1 validation.
3. **Round 1 (45 min):** de-bias researchers with 10 OECD countries. Release hints one by one; hint 5
   is about the moves.
4. **Round 2 (45 min):** hand out round 2 (figures 06, 07, 10, 11). Cross-validate by country, then
   turn to the moves (task B).
5. **Reveal (30 min):** score the submissions, show `I1`/`I2` and section 8 of the solution.

If time is short, drop task B and use the moves only as hint 5.

## Results of the worked solution

The tables show the mean absolute log error against the full truth (0.09 ≈ 9 % typical error).

**A. Researchers (300 rows)**

| method | easy | medium | hard |
|---|---|---|---|
| raw profiles | 1.43 | 1.70 | 1.72 |
| one global factor, round 1 | 0.76 | 0.98 | 1.01 |
| GDP power law, round 1 | 0.23 | 0.32 | 0.36 |
| slope taken from the round-1 moves (2c) | **0.05** | 0.31 | 0.35 |
| GDP power law + sex, round 2 | 0.08 | 0.25 | 0.29 |
| GDP hinge (knot by CV) + sex, round 2 | 0.05 | 0.14 | 0.21 |
| … floored rows = 5 profiles, blocked → official model | 0.05 | **0.09** | **0.16** |
| "official" model only (UNESCO + GDP, ignores AcademiNet) | 0.46 | 0.46 | 0.46 |
| precision-weighted combination | 0.05 | 0.09 | 0.17 |

**B. Moves (1,751 corridors)**

| method | easy | medium | hard |
|---|---|---|---|
| raw moves | 1.24 | 1.51 | 1.57 |
| (moves + 0.5) / predicted corridor coverage | 0.20 | 0.24 | 0.29 |
| reverse corridor + gravity model only | 0.39 | 0.40 | 0.42 |
| precision-weighted combination | **0.17** | **0.20** | **0.24** |

In *medium*, round 2 recovers the true parameters: 0.59 · min(GDP/60k, 1)^0.69, with an extra
^0.40 for women. The CV picks the knot at 60k, and the share who update their profile is estimated
at 0.78.

The 90 % intervals cover 86 % of the researcher rows and 90 % of the moves. They are slightly too
narrow for the researchers.

Worth discussing:
* **Round 1, the slope from the moves.** It works brilliantly in *easy* (0.05) but hardly helps in
  *medium* and *hard*. The moves only identify the average slope of women and men, and round 1 cannot
  identify the gender gap. Assumptions and other data help only as far as they reach.
* **The saturation.** A straight power law fitted to round 2 is three times worse than the hinge.
  Look at the residuals.
* **Blocked countries.** They are flagged with a noisy yardstick (UNESCO): robust z < −3 on
  log(profiles / UNESCO).
  * CHN (z ≈ −4.4) and IRN (−3.3) are found.
  * In *hard*, RUS (−2.9) and BLR (−2.1) are missed and keep errors of about 1.5. Russia sits right at
    the threshold: would students flag it, knowing about the 2022 sanctions?
  * The next ordinary country is at about −1.9.
* **Censoring.** The floor "< 10" means the true value is between 1 and 9 profiles. Plugging in 5
  beats both ignoring the floor and the official model.
* **The official model is weak.** UNESCO counts R&D staff, which is a different definition. With a
  log error SD of about 0.55 it gets little weight, except for blocked countries.
* **Small moves.** For corridors with a few moves, Poisson noise dominates. Here the reverse corridor
  (migration is reciprocal) adds information. The combination helps most for corridors with 0–2
  scraped moves.
