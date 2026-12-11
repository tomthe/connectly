# Connectly website (instructor notes)

A fake social network (big letters, big buttons) with an Ads Manager whose "Reachable Audience (MAU)" comes from a
small PHP API. Students explore the Ads Manager, find the API call in the browser's developer tools
(Network tab) and scrape it by country × age group; the 2026 rows of `data/students/connectly_scraped.csv` are what they should get.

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

1. `Rscript R/07_make_web_data.R` (from the project root) writes `web/api/data/connectly.json`.
2. Copy the whole `web/` folder to a web server with PHP ≥ 7.4 (no database, no extensions needed; APCu is used if present).
3. In `api/config.php` you can switch off age targeting
   and request logging.
4. **Protect `api/data/`** - otherwise students simply download the JSON. The included `.htaccess` files do this on
   Apache (needs `AllowOverride All`). On nginx add `location ~ ^/[^/]*/?api/(data|logs)/ { deny all; }` (adapt the path),
   or move `data/` outside the web root and change the path in `api/lib.php`.
5. `api/logs/` must be writable by the web server if you want the request log (`logs/requests.log`, one JSON line
   per request - nice to show afterwards who scraped how much).

Local test: `php -S 127.0.0.1:8000 -t web` (the built-in server ignores `.htaccess`).

Performance: one request decodes a 220 kB JSON (~2 ms, once with APCu) and sums a few hundred numbers. A full
scrape is 216 countries × 10 age groups × 2-3 genders = 4,320-6,480 requests; 100 students = ~650,000 requests,
~20 minutes of CPU without APCu. Ask students to add a small delay (`req_throttle()`).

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
    "age_min": 20, "age_max": 65,
    "interests": ["cars", "golf"]
  }
}
```

* `access_token`: any string `cx_` + 24 hex digits (students copy theirs from the request or from localStorage).
* `genders`: `[]` / omitted = all; `age_min`, `age_max`: whole numbers 20-65, `age_max` 65 = "65+" (Facebook's convention).
  The Ads Manager offers 5-year steps (20-24 … 60-64, 65+); the API accepts any whole ages (users are spread
  evenly within the 5-year groups, so 52-52 gives a fifth of 50-54). Internally the open group 65+ is 65-69 … 80+.
* `interests`: `[]` = everybody; several interests are combined with OR (independence assumed).
* `objective` does not change the audience (as on Facebook); it only changes the cost estimate in the page.

Answer:

```json
{"estimate_ready": true, "estimate_mau": 14000000, "below_minimum": false, "objective": "traffic",
 "targeting": {"countries": ["DEU"], "genders": ["female"], "age_min": 20, "age_max": 65, "interests": []}}
```

The sum over the selected country × gender × age cells is rounded to 2 significant digits and floored at 1,000
(`below_minimum: true`, shown as "< 1,000"). A query for one country × gender (f, m or both) × age group reproduces
the 2026 rows of `data/students/connectly_scraped.csv` exactly (checked for all 6,480 rows).
Errors: `{"error": {"code": 400, "message": "..."}}` (401 without valid token, 405 for GET).

Example scraper (R):

```r
library(httr2)
reach <- function(iso3, sex, age_min, age_max, token) {
  request("https://<server>/connectly/api/reach.php") |>
    req_body_json(list(access_token = token,
                       targeting = list(countries = list(iso3), genders = list(sex),
                                        age_min = age_min, age_max = age_max))) |>
    req_perform() |> resp_body_json() |> _$estimate_mau
}
```

## Data behind the API (`R/07_make_web_data.R`)

Per country × sex: unrounded 2026 `users_raw` from 02 in the age groups 20-24 … 75-79, 80+, and
made-up interest shares (the same in every age group) `base × sex ratio × (GDP pc / 20,000)^slope × noise`.
Demography is tiny on purpose (~0.06 %).
Things students can discover: rounding, the floor, that sums of rounded parts ≠ rounded sums,
that combining countries can recover hidden small counts (differencing attack on "< 1,000").
