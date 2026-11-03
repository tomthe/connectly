# Connectly website (instructor notes)

A fake social network for people 50+ with an Ads Manager whose "Reachable Audience (MAU)" comes from a
small PHP API. Students explore the Ads Manager, find the API call in the browser's developer tools
(Network tab) and scrape it to build the dataset of R/02_make_dataset.R themselves.

## Pages

| page | content |
|---|---|
| `index.html` | landing page and login (any login works; it creates an `access_token` in localStorage) |
| `feed.html` | news feed with posts, comments, sponsored posts, sidebar ads |
| `profile.html?id=<name>` | fake profiles (gertrude, walter, brenda, harold, peggy, kenji, rosa, dieter, joyce, `me`; anything else = random) |
| `ads.html` | Ads Manager: objective → audience (live estimate) → ad → budget → buy |
| `receipt.html` | congratulations + receipt ("hand the money to your instructor") |

Menu: ☰ Menu → "Advertising & Ads Manager". Images: see `web/IMAGE_PROMPTS.md` (delete it before deploying
if you like); missing images show placeholders. This file lives outside `web/` so students cannot read it.

## Deploy

1. `Rscript R/07_make_web_data.R` (from the project root) writes `web/api/data/connectly_{easy,medium,hard}.json`.
2. Copy the whole `web/` folder to a web server with PHP ≥ 7.4 (no database, no extensions needed; APCu is used if present).
3. Pick the variant in `api/config.php` (`medium` by default). There you can also switch off age targeting
   and request logging.
4. **Protect `api/data/`** - otherwise students simply download the JSON. The included `.htaccess` files do this on
   Apache (needs `AllowOverride All`). On nginx add `location ~ ^/[^/]*/?api/(data|logs)/ { deny all; }` (adapt the path),
   or move `data/` outside the web root and change the path in `api/lib.php`.
5. `api/logs/` must be writable by the web server if you want the request log (`logs/requests.log`, one JSON line
   per request - nice to show afterwards who scraped how much).

Local test: `php -S 127.0.0.1:8000 -t web` (the built-in server ignores `.htaccess`).

Performance: one request decodes a 200 kB JSON (~2 ms) and sums a few hundred numbers; 100 students scraping
434 cells each = 43,400 requests, a few minutes of CPU on any server.

## API

`GET api/options.php` - countries (ISO3, name, region), regions, interests, age range, objectives.

`POST api/reach.php` with a JSON body:

```json
{
  "access_token": "cx_0123456789abcdef01234567",
  "objective": "traffic",
  "targeting": {
    "countries": ["DEU", "FRA"],
    "genders": ["female"],
    "age_min": 18, "age_max": 65,
    "interests": ["cars", "golf"]
  }
}
```

* `access_token`: any string `cx_` + 24 hex digits (students copy theirs from the request or from localStorage).
* `genders`: `[]` / omitted = all; `age_min`, `age_max`: whole numbers 18-65, `age_max` 65 = "65+" (Facebook's convention).
  Users exist only at ages 50-69 (four 5-year bands, spread evenly within a band), so e.g. 18-49 gives "< 1,000",
  52-52 gives a fifth of the 50-54 band, and 65+ = 65-69. Students can find the 50 cut-off by probing; the 69 cut-off
  stays hidden behind "65+".
* `interests`: `[]` = everybody; several interests are combined with OR (independence assumed).
* `objective` does not change the audience (as on Facebook); it only changes the cost estimate in the page.

Answer:

```json
{"estimate_ready": true, "estimate_mau": 6700000, "below_minimum": false, "objective": "traffic",
 "targeting": {"countries": ["DEU"], "genders": ["female"], "age_min": 18, "age_max": 65, "interests": []}}
```

The sum over the selected country × gender cells is rounded to 2 significant digits and floored at 1,000
(`below_minimum: true`, shown as "< 1,000"). A single country × gender query reproduces
`data/<variant>/students/connectly_users.csv` exactly (checked for all 434 rows).
Errors: `{"error": {"code": 400, "message": "..."}}` (401 without valid token, 405 for GET).

Example scraper (R):

```r
library(httr2)
reach <- function(iso3, sex, token) {
  request("https://<server>/connectly/api/reach.php") |>
    req_body_json(list(access_token = token,
                       targeting = list(countries = list(iso3), genders = list(sex)))) |>
    req_perform() |> resp_body_json() |> _$estimate_mau
}
```

## Data behind the API (`R/07_make_web_data.R`)

Per country × sex: unrounded `users_raw` from 02, WDI shares of the four age groups (no extra bias by age), and
made-up interest shares `base × sex ratio × (GDP pc / 20,000)^slope × noise`. Demography is tiny on purpose
(~0.06 %): 84 % of country × sex cells are below 1,000.
Things students can discover: rounding, the floor, that sums of rounded parts ≠ rounded sums,
that combining countries can recover hidden small counts (differencing attack on "< 1,000").
