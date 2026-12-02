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
| 6 | dbt staging (13 models, 72 tests) | Done |
| 7 | Dimensions | Done |
| 8 | Facts | In progress |
| 9 | Reporting models (answers to Q1-Q4) | Planned |
| 10-11 | Incremental models, GitHub Actions | Planned |
| 12 | Documentation, dashboard | Planned |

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
        main_marts          dimensions and facts (star schema)
     ▼
        reporting           one table per question (Stage 9)
```

**Raw layer principles:** every API response is stored unchanged as JSON, with when it was loaded, the endpoint and the request parameters. Raw tables are append-only, so the warehouse can be rebuilt without calling the API again. All reshaping happens in dbt.

## Data and sampling

- **Match list:** every professional match since 2024-08-01 (about 58,000), paged back through `/proMatches`.
- **Sample:** full match detail is one API call per match, and the free tier allows about 2,000-3,000 calls a day. So the project uses a **stratified, reproducible sample**: 1,000 matches per patch, drawn with a fixed seed from an `md5` hash of the match ID, so the same seed always gives the same sample.
- **Scope:** premium and professional leagues only (amateur and excluded tiers removed), and **Captains Mode only**, the competitive draft format. That leaves 941-994 matches per patch. Every rate in the reports shows the number of matches it's based on.

Patches ran very different lengths (92 to 252 days), and listed matches scale with length (about 80 a day). Without stratifying, a random sample would be dominated by the longest patches.

## Data model

**Staging** (`models/staging/opendota/`): one model per entity, from `stg_opendota__heroes` to `stg_opendota__player_purchases`. A base model keeps the latest response per match once, so every match-detail model starts from the same rows.

**Dimensions** (`models/marts/`):

| Model | Grain | Notes |
|---|---|---|
| `dim_patches` | One row per patch | Half-open validity windows, current and in-scope flags, days live |
| `dim_heroes` | One row per hero | Primary attribute decoded |
| `dim_items` | One row per item ID | Includes retired IDs seen in matches, as "Unknown Item" rows |
| `dim_date` | One row per day | Calendar attributes and the patch live that day |

**Facts** (Stage 8): matches, picks and bans, player match stats, final items, purchases, objectives.

## Engineering notes

A few problems worth recording, and how they were solved:

- **Out of memory unnesting a large JSON array.** The leagues response holds 10,414 leagues in one document. A lateral join (`from t, unnest(t.response::json[])`) carried the whole document onto every row and used 25 GB. Unnesting in the `select` list fixed it.
- **Out of memory parsing match documents.** Each match is about 282 KB of JSON. Extracting about 14 fields with separate `->>` calls ran out of memory even with a 16 GB cap. Parsing each document once with `json_transform` brought the model to 3.5 seconds.
- **A second game mode hidden in the data.** Some "pro" matches were All Pick or All Draft, where bans are player nominations rather than a captain's choice. They were found by checking that every match had 24 picks and bans, and excluded (decision D9).
- **Tests can't see missing rows.** An inner join to the patch windows silently dropped every day of the current patch (whose window has no end). A singular test now checks `dim_date` has one row per day.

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

The database is created at `data/dota.duckdb` (not committed). DuckDB allows one writer at a time, so close other connections (for example DBeaver) before running ingestion or dbt.

## Repository layout

```
ingestion/          Python: API client, warehouse helpers, one script per load
transform/          dbt project
  models/staging/   staging and base models
  models/marts/     dimensions and facts
  tests/            singular tests
docs/               project plan, decisions and findings
data/               DuckDB database and API samples (gitignored)
```

## Decisions

Key decisions, with the reasoning, are recorded in [`docs/project_plan.md`](docs/project_plan.md). For example: the five-patch window (D1), filtering league tiers before sampling (D2), the sample size (D4), Captains Mode only (D9), and why hero and item attributes are current values only (D10).

## Data source

Match data from the [OpenDota API](https://www.opendota.com/), a free, open-source Dota 2 statistics platform. This project is not affiliated with OpenDota or Valve.
