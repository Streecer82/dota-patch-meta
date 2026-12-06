# Dota 2 Patch Meta Tracker

How does each Dota 2 patch change professional play? This project pulls professional match data from the [OpenDota API](https://docs.opendota.com/) into DuckDB with Python, and turns it into a tested star schema with dbt.

It answers four questions for each patch from 7.37 (August 2024) to 7.41 (current):

| # | Question |
|---|---|
| Q1 | How do each hero's pick, ban and win rates change between patches? |
| Q2 | How does gameplay change: game length, kills, objectives? |
| Q3 | How does each hero's performance change: GPM, kills, deaths, assists? |
| Q4 | Which items are bought most, and when in the game? |

## Status

| Stage | | Status |
|---|---|---|
| 1-3 | Setup, plan, API exploration | Done |
| 4-5 | Ingestion: reference data, match list, sample, match details | Done |
| 6 | dbt staging: 13 models | Done |
| 7 | Dimensions: patches, heroes, items, date | Done |
| 8 | Facts: six fact tables and the scope model | Done |
| 9 | Reports answering Q1-Q4, and semantic-layer building blocks | Done |
| 10 | Incremental models for the expensive JSON parsing | Done |
| 11 | GitHub Actions: scheduled ingestion and dbt build | Planned |
| 12 | Semantic layer and an AI chatbot that queries it; documentation | Planned |

## Findings

From 4,857 Captains Mode matches in premium and professional leagues (941 to 994 per patch). Full tables and caveats are in [`docs/project_plan.md`](docs/project_plan.md), section 11.

**Q1, the hero meta.** The data shows the balance cycle directly: four of the ten heroes whose contest rate rose most in a patch were among the ten that fell most in the next. Jakiro was picked or banned in **86.5%** of 7.40 matches, then fell 79 points in 7.41 (300 picks to 49). Lone Druid in 7.41 was the clearest "ban it, don't play it" hero: banned in 58.6% of matches, picked in 10.7%, and won 66% of the 103 games it was let through.

**Q2, gameplay.** Games got longer in every patch, from **33.6 to 40.9 minutes** on average (+22%), while kills per minute fell 23% and kills per game stayed roughly flat: the same fighting, spread over longer games. Roshan kills rose from 1.34 to 1.98 per match. The early game barely changed (first blood at about 1.5 minutes, first tower at about 10), and side balance stayed within chance of 50%.

**Q3, hero performance.** The most reliable shifts are large-sample ones, such as Tiny's +196 GPM in 7.41 (193 games) and Windranger's -161 in 7.38 (198 games). The most extreme movers are mostly heroes with 20 to 30 games whose numbers swing back the next patch, which looks more like small-sample noise than balance changes. A larger sample is planned.

**Q4, items.** The ten most bought items hardly changed across two years of patches (boots, Tango, Iron Branch, Magic Stick and Wand, Town Portal Scrolls, wards, Clarity). The changes are in sustain: Clarity rose from 51% to 71% of players, and Ring of Health, Ring of Regen and Faerie Fire each gained 10 to 20 points in a single patch, alongside the longer games in Q2.

**Limitations:** one sample of about 1,000 matches per patch; no player positions, so performance changes mix role changes with balance changes; item costs are current, not per patch; Tormentor kills are missing from early parsed data; causes such as nerfs are inferred from the data, not checked against patch notes.

## Architecture

```
OpenDota API
     │  Python (requests): rate-limited, retries, resumable
     ▼
DuckDB  raw_opendota        raw JSON responses + load metadata, append-only
     │  dbt
     ▼
        main_staging        one model per entity: typed, renamed, deduplicated, unnested
     ▼
        main_intermediate   the analysis scope, defined once
     ▼
        main_marts          dimensions and facts (star schema)
     ▼
        main_reports        one table per question
```

**Raw layer principles:** every API response is stored unchanged as JSON, with when it was loaded, the endpoint and the request parameters. Raw tables are append-only, so the warehouse can be rebuilt without calling the API again. All reshaping happens in dbt.

## Data and sampling

- **Match list:** every professional match since 2024-08-01 (about 58,000), paged back through `/proMatches`.
- **Sample:** full match detail is one API call per match, and the free tier allows about 2,000-3,000 calls a day. So the project uses a **stratified, reproducible sample**: 1,000 matches per patch, drawn with a fixed seed from an `md5` hash of the match ID, so the same seed always gives the same sample.
- **Scope:** premium and professional leagues only, and **Captains Mode only**, the competitive draft format. That leaves **4,857 matches**: 941 to 994 per patch. Every rate in the reports shows the number of matches it's based on.

Patches ran very different lengths (92 to 252 days), and listed matches scale with length (about 80 a day). Without stratifying, a random sample would be dominated by the longest patches.

## Data model

**Staging** (`models/staging/opendota/`): one model per entity, from `stg_opendota__heroes` to `stg_opendota__player_purchases`. A base model keeps the latest response per match once, so every match-detail model starts from the same rows.

**Intermediate** (`models/intermediate/`): `int_matches_in_scope` holds the in-scope match IDs (sampled and Captains Mode). Every fact inner-joins to it, so the scope rule lives in one place.

**Dimensions** (`models/marts/`):

| Model | Grain | Notes |
|---|---|---|
| `dim_patches` | One row per patch | Half-open validity windows, current and in-scope flags, days live |
| `dim_heroes` | One row per hero | Primary attribute decoded |
| `dim_items` | One row per item ID | Includes retired IDs seen in matches, as "Unknown Item" rows |
| `dim_date` | One row per day | Calendar attributes and the patch live that day |

**Facts** (`models/marts/`):

| Model | Grain |
|---|---|
| `fct_matches` | One row per match: result, duration, scores, league |
| `fct_player_match_stats` | One row per player per match |
| `fct_picks_bans` | One row per pick or ban |
| `fct_player_final_items` | One row per filled item slot at the end of a match |
| `fct_item_purchases` | One row per purchase |
| `fct_match_objectives` | One row per objective event (buildings, first blood, Roshan, Tormentor) |

| `fct_match_objective_summary` | One row per parsed match: first blood and first tower times, building, Roshan and Tormentor counts |
| `fct_player_match_items` | One row per player per item bought or held at the end of a match |

Every fact carries `match_id`, `patch_id` and `date_day`, and every key is tested against its dimension. The last two are building blocks for measures that need a step a metric can't do on its own (a median of first-event times, for example).

**Reports** (`models/reports/`): one table per question, each with every rate beside the count it's based on.

| Model | Grain | Answers |
|---|---|---|
| `rpt_hero_patch_meta` | One row per hero per patch (every hero, including undrafted ones) | Q1 |
| `rpt_patch_gameplay` | One row per patch | Q2 |
| `rpt_hero_patch_performance` | One row per hero per patch | Q3 |
| `rpt_item_patch_popularity` | One row per item per patch | Q4 |

Every Stage 9 table is shaped for the semantic layer planned for Stage 12: a single-column key, a date to aggregate over, shared key names and counts stored beside every rate.

## Testing

Tests run at every layer with `dbt build`, each model's tests straight after the model:

- **Grain:** every model's key is tested for uniqueness (composite keys with `dbt_utils.unique_combination_of_columns`).
- **Integrity:** every fact key has a `relationships` test to its dimension, so reports can inner-join safely.
- **Business rules** as singular tests: every match has exactly 10 players (5 per side); every Captains Mode draft has 10 picks and at most 14 bans; every patch keeps at least 900 matches in scope; `dim_date` has one row per day; patch windows are contiguous with exactly one current patch.
- **Reconciliation:** player kills never exceed their side's score (holds in all 4,857 matches); report picks match `fct_picks_bans`; purchases match from the fact through to the Q4 report; pick rates add up to exactly 10 per patch (every match has 10 picks).
- **Report sanity:** every rate is between 0 and 1, and contest rate is never below pick or ban rate.
- **Known gaps as warnings:** 10 internal items without display names, and 11 final-inventory rows with retired item IDs. Both are explained, and neither reaches a report.

## Engineering notes

A few problems worth recording, and how they were solved:

- **Out of memory unnesting a large JSON array.** The leagues response holds 10,414 leagues in one document. A lateral join (`from t, unnest(t.response::json[])`) carried the whole document onto every row and used 25 GB. Unnesting in the `select` list fixed it.
- **Out of memory parsing match documents.** Each match is about 282 KB of JSON. Extracting about 14 fields with separate `->>` calls ran out of memory even with a 16 GB cap. Parsing each document once with `json_transform` brought the model to 3.5 seconds.
- **A second game mode hidden in the data.** Some "pro" matches were All Pick or All Draft, where bans are player nominations rather than a captain's choice. They were found by checking that every match had 24 picks and bans, and excluded (decision D9).
- **Tests can't see missing rows.** An inner join to the patch windows silently dropped every day of the current patch (whose window has no end). Count-based tests now start from the parent table (every match, every in-scope patch, every day), so a missing child fails instead of being skipped.
- **Fan-out.** Joining objectives to the player fact on `match_id` alone multiplied every event by 10. Every child fact's row count is now checked against its source.
- **Incremental models where they pay off.** Parsing match JSON is the most expensive step, so the base model and the six match-detail staging models are incremental (`delete+insert` on `match_id`, re-reading a small overlap so nothing is missed). A run with no new data went from 36 seconds to 3.6. Facts and reports stay full rebuilds: they take seconds, and incremental logic would add risk. An incremental build was proven identical to a full rebuild with `except all` in both directions, including after re-fetching matches.
- **Unknown results stay unknown.** Win flags compare each side with the match's winning side, so a match without a result gives NULL rather than counting as a loss and lowering win rates.

## Running it

Requires Python 3.12. Commands are for Windows PowerShell.

```powershell
# Set up
git clone https://github.com/Streecer82/dota-patch-meta.git
cd dota-patch-meta
py -V:3.12 -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r requirements.txt

# Ingest (each script is resumable: rerun to continue after a rate limit)
python ingestion/load_reference.py      # heroes, patches, items, leagues
python ingestion/load_match_list.py     # all pro matches since 2024-08-01
python ingestion/draw_sample.py         # the stratified sample (once)
python ingestion/load_match_details.py  # ~5,000 calls: takes 2+ days on the free tier

# Transform and test
cd transform
dbt deps
dbt build
```

The database is created at `data/dota.duckdb` (not committed). DuckDB allows one writer at a time, so close other connections (for example DBeaver, or editor extensions that run dbt in the background) before running ingestion or dbt.

## Repository layout

```
ingestion/              Python: API client, warehouse helpers, one script per load
transform/              dbt project
  models/staging/       staging and base models
  models/intermediate/  the analysis scope
  models/marts/         dimensions and facts
  models/reports/       one table per question
  tests/                singular tests
docs/                   project plan, decisions and findings
data/                   DuckDB database and API samples (gitignored)
```

## Decisions

Key decisions, with the reasoning, are recorded in [`docs/project_plan.md`](docs/project_plan.md). For example: the five-patch window (D1), filtering league tiers before sampling (D2), the sample size (D4), Captains Mode only (D9), and why hero and item attributes are current values only (D10).

## Data source

Match data from the [OpenDota API](https://www.opendota.com/), a free, open-source Dota 2 statistics platform. This project is not affiliated with OpenDota or Valve.
