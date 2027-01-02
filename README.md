# Dota 2 Patch Meta Tracker

How does each Dota 2 patch change professional play? This project pulls professional match data from the [OpenDota API](https://docs.opendota.com/) into DuckDB with Python, turns it into a tested star schema with dbt, keeps it up to date every week, and lets you **ask questions about the pro meta in plain English** through a semantic layer and an AI agent.

It covers **every Captains Mode match in premium and professional leagues** from patch 7.37 (August 2024) onwards, about 35,000 matches, and answers four questions for each patch:

| # | Question |
|---|---|
| Q1 | How do each hero's pick, ban and win rates change between patches? |
| Q2 | How does gameplay change: game length, kills, objectives? |
| Q3 | How does each hero's performance change: GPM, kills, deaths, assists? |
| Q4 | Which items are bought most, and when in the game? |

## Status

Complete: every planned stage is done. Optional next steps are listed at the end.

| Stage | | Status |
|---|---|---|
| 1-3 | Setup, plan, API exploration | Done |
| 4-5 | Ingestion: reference data, match list, sample, match details | Done |
| 6 | dbt staging: 13 models | Done |
| 7 | Dimensions: patches, heroes, items, date | Done |
| 8 | Facts: the scope model and eight fact tables | Done |
| 9 | Reports answering Q1-Q4, and semantic-layer building blocks | Done |
| 10 | Incremental models for the expensive JSON parsing | Done |
| 11 | Full coverage, a weekly scheduled run, and CI on every pull request | Done |
| 12 | Semantic layer (Wren) and an AI chatbot (Claude Code) that answers through it | Done |

## Ask it a question

The marts and reports are described in a **semantic layer** ([Wren](https://github.com/Canner/WrenAI)): every table, column, relationship and business rule, taken from the dbt documentation. An AI agent (Claude Code) answers questions by querying that layer, so it uses the same definitions and rules as the reports, and every answer comes with the SQL behind it.

Examples, checked against the reports:

> **Which hero was most contested in 7.41?**
> Lone Druid, picked or banned in 67.7% of matches, then Hoodwink (67.1%) and Puck (59.7%).

> **What's Lone Druid's win rate in 7.41, and is it reliable?**
> 59.8% over 376 games: reliable (100+ picks), with a margin of about ±5 points.

> **How did Jakiro's contest rate change from 7.40 to 7.41?**
> From 86.1% to 8.8%: down 77 points, the biggest fall in the data.

> **Does one side win more often?**
> Yes: Radiant won 51.2% to 53.5% of matches in every patch, and 50% is outside the 95% range each time. The data can't say whether that's the map or which teams choose Radiant.

The agent follows the project's rules (`semantic/knowledge/rules/dota.md`): it checks `is_reliable` before comparing win rates, rebuilds rates from counts rather than averaging them across patches, and says when a number comes from the live patch.

## Findings

From every in-scope match: 12,173 / 4,994 / 11,020 / 2,515 / 3,932 matches for 7.37-7.41. Each finding was also checked against an earlier 1,000-per-patch sample. Full tables and caveats are in [`docs/project_plan.md`](docs/project_plan.md), section 11.

**The sample got every headline right.** Large effects (hero meta swings of 40-80 points, gameplay trends, item changes) held to within a few points on the full data. Full coverage corrected small effects the sample was too small to see, and extreme values from tiny samples.

**Q1, the hero meta.** The balance cycle is visible and common: of the 30 heroes with the biggest contest-rate rise in a patch, 16 were among the biggest fallers in the next. Jakiro was picked or banned in **86%** of 7.40 matches, then fell 77 points in 7.41, and went through the cycle twice. Lone Druid in 7.41 was the clearest "ban it, don't play it" hero: banned in 58% of matches, picked in 10%, and won 60% of the 376 games it was let through.

**Q2, gameplay.** Games got longer in every patch, from **33.6 to 40.6 minutes** on average (+21%), while kills per minute fell 22% and kills per game stayed roughly flat: the same fighting, spread over longer games. Roshan kills rose, per match and per minute. The early game barely changed (first blood at about 1.5 minutes, first tower at about 10). **Radiant wins slightly more often** (51-54%) in every patch, a real effect the sample had called "within chance".

**Q3, hero performance.** Large-sample shifts held up: Tiny +198 GPM in 7.41 (739 games), Windranger −168 in 7.38 (971). Comparing with the sample showed **regression to the mean** directly: extreme movers based on under 15 sample games disappeared with full data, while big changes on 25+ games mostly held. Several 7.41 risers partly reflect longer games lifting GPM across the patch.

**Q4, items.** The ten most bought items hardly changed across two years of patches. Clarity rose from 52% to 70% of players and Faerie Fire from 28% to 55%, alongside the longer games. Ring of Health and Ring of Regen jumped in 7.40 and fell back in 7.41: a one-patch spike, not a trend.

**Limitations:** no player positions, so performance changes mix role changes with balance changes; no team strength, so the Radiant advantage can't be split into map and side choice; item costs and availability are current, not per patch; Tormentor kills are missing from early parsed data; causes such as nerfs are inferred from the data, not checked against patch notes.

## Architecture

```
OpenDota API
     │  Python (requests): rate-limited, retries, resumable; stops cleanly on rate limits
     ▼
DuckDB  raw_opendota        raw JSON responses + load metadata, append-only
     │  dbt
     ▼
        main_staging        one model per entity: typed, deduplicated, unnested (incremental)
     ▼
        main_intermediate   the analysis scope, defined once
     ▼
        main_marts          dimensions and facts (star schema)
     ▼
        main_reports        one table per question
     │  refresh_serving_db.py
     ▼
data/serving/dota_serving.duckdb   16 MB read-only copy: dimensions, match-level facts, reports
     │  Wren (semantic layer: models, relationships, descriptions, business rules)
     ▼
Claude Code                 answers questions in plain English, with the SQL behind each answer
```

- **Weekly run:** `run_daily.ps1`, scheduled with Windows Task Scheduler, loads reference data, new matches and their details, then runs `dbt build`, refreshes the serving copy and checks source freshness. Every step is logged; the run stops at the first failure.
- **CI:** every pull request runs `dbt build --empty` on GitHub Actions against empty raw tables: every model and test compiles and runs in about a minute, with no data or API calls. `main` is protected, so nothing merges without a passing check.

**Raw layer principles:** every API response is stored unchanged as JSON, with when it was loaded, the endpoint and the request parameters. Raw tables are append-only, so the warehouse can be rebuilt without calling the API again. All reshaping happens in dbt.

## Data and scope

- **Match list:** every professional match since 2024-08-01, paged back through `/proMatches`, then topped up weekly back to a checkpoint (with a 3-day lookback for late listings).
- **Match details:** one API call per match for every eligible match: about 37,000, backfilled over about two weeks within the free tier's limits, with 0 recorded failures. New matches are fetched weekly from a newest-first queue.
- **Scope:** premium and professional leagues, **Captains Mode only** (the competitive draft format), patch 7.37 onwards. New patches come into scope automatically. The live patch is included but labelled, because its numbers are still changing.
- **Original sample:** the project started with a stratified, reproducible sample of 1,000 matches per patch. It's kept and flagged (`is_in_original_sample`), so the earlier findings can be reproduced and compared.

## Data model

**Staging** (`models/staging/opendota/`): one model per entity. A base model keeps the latest response per match, so every match-detail model starts from the same rows. The expensive JSON parsing is incremental.

**Intermediate** (`models/intermediate/`): `int_matches_in_scope` holds the in-scope matches. Every fact joins to it, so the scope rule lives in one place.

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
| `fct_matches` | One row per match: result, duration, scores, league, sample flag |
| `fct_player_match_stats` | One row per player per match |
| `fct_picks_bans` | One row per pick or ban |
| `fct_player_final_items` | One row per filled item slot at the end of a match |
| `fct_item_purchases` | One row per purchase |
| `fct_match_objectives` | One row per objective event (buildings, first blood, Roshan, Tormentor) |
| `fct_match_objective_summary` | One row per parsed match: first blood and first tower times, building, Roshan and Tormentor counts |
| `fct_player_match_items` | One row per player per item bought or held at the end of a match |

**Reports** (`models/reports/`): one table per question, each with every rate beside the count it's based on, shaped for the semantic layer (a single-column key, a date, shared key names).

| Model | Grain | Answers |
|---|---|---|
| `rpt_hero_patch_meta` | One row per hero per patch | Q1 |
| `rpt_patch_gameplay` | One row per patch | Q2 |
| `rpt_hero_patch_performance` | One row per hero per patch | Q3 |
| `rpt_item_patch_popularity` | One row per item per patch | Q4 |

**Shared rules as project variables:** `first_patch_in_scope` (56, patch 7.37) and `min_reliable_picks` (100) live in `dbt_project.yml`, so each rule is defined once.

**Reliability:** hero win rates and performance are flagged unreliable below 100 picks. At 100 games the 95% margin of error on a win rate is at most about ±10 points; at the earlier bar of 20 it was ±22. Pick, ban and contest rates are never gated, so a hero falling out of the meta stays visible.

## Testing

Tests run at every layer with `dbt build`, each model's tests straight after the model, so a failure stops everything downstream:

- **Grain:** every model's key is tested for uniqueness (composite keys with `dbt_utils.unique_combination_of_columns`).
- **Integrity:** every fact key has a `relationships` test to its dimension. An unknown patch stops the build; unknown leagues and items warn.
- **Business rules** as singular tests: every match has exactly 10 players; every recorded Captains Mode draft has 10 picks (5 per side) and at most 14 bans; every finished patch keeps at least 2,000 matches in scope; `dim_date` has one row per day; patch windows are contiguous with exactly one current patch.
- **Reconciliation:** report picks match `fct_picks_bans`; purchases match from the fact through to the Q4 report; pick rates add up to exactly 10 per patch; player kills never exceed their side's score (warns: 1 off-by-one in about 35,000 matches).
- **Report sanity:** every rate is between 0 and 1, and contest rate is never below pick or ban rate.
- **Freshness:** `match_details` warns after 8 days without a load and errors after 15 (one or two missed weekly runs).
- **Known gaps as warnings:** 10 internal items without display names; 93 final-inventory rows with retired item IDs; 5 matches where OpenDota recorded no draft.
- **CI:** every model and test except row-count tests runs against empty data on every pull request.

## Engineering notes

A few problems worth recording, and how they were solved:

- **Out of memory unnesting a large JSON array.** The leagues response holds about 10,400 leagues in one document. A lateral join carried the whole document onto every row and used 25 GB. Unnesting in the `select` list fixed it.
- **Out of memory parsing match documents.** Each match is about 280 KB of JSON. Extracting fields with separate `->>` calls ran out of memory even with a 16 GB cap. Parsing each document once with `json_transform` fixed it.
- **A second game mode hidden in the data.** Some "pro" matches were All Pick or All Draft. They were found by checking that every match had 24 picks and bans, and excluded.
- **Tests can't see missing rows.** An inner join silently dropped every day of the current patch. Count-based tests now start from the parent table, so a missing child fails instead of being skipped.
- **Incremental where it pays off.** The base model and six match-detail staging models are incremental (`delete+insert` on `match_id`, with a small overlap). At full coverage an incremental build takes about 9 seconds against 4 minutes 40 for a full refresh, and the two were proven identical with `except all` in both directions.
- **Rate limits are a normal day, not a crash.** Repeated 429s stop a run cleanly (nothing recorded, the queue resumes next run); a temporary 5xx skips one match; three 5xx in a row stop the run; only a 4xx is recorded as a permanent failure.
- **A new patch caught by a test.** A new patch (ID 61) arrived mid-backfill, before OpenDota's patch list knew it. The patch relationships test stopped the build until the next reference load.
- **Denominators follow the data.** Five matches have no draft recorded, so draft rates divide by matches with a recorded draft, not all matches.
- **The semantic layer reads its own copy.** DuckDB allows one writer at a time, and Wren opens every `.duckdb` file in its folder, so Wren reads a 16 MB serving copy in its own folder. The copy is built in a temporary file and swapped in, so Wren never sees a half-built database and never blocks the weekly run.

## Running it

Requires Python 3.12 and Windows PowerShell. DuckDB allows one writer at a time, so close other connections (for example DBeaver) before running ingestion or dbt.

```powershell
# Set up
git clone https://github.com/Streecer82/dota-patch-meta.git
cd dota-patch-meta
py -3.12 -m venv .venv
.venv\Scripts\python.exe -m pip install -r requirements.txt

# First load (each script is resumable: rerun to continue after a rate limit)
.venv\Scripts\python.exe ingestion\load_reference.py     # heroes, patches, items, leagues
.venv\Scripts\python.exe ingestion\load_match_list.py    # all pro matches since 2024-08-01
.venv\Scripts\python.exe ingestion\load_match_details.py # up to 2,500 per run; the full history takes about two weeks

# Transform and test
cd transform
..\.venv\Scripts\dbt.exe deps
..\.venv\Scripts\dbt.exe build
cd ..

# After that, one command does the whole weekly run (schedule it with Task Scheduler)
powershell -ExecutionPolicy Bypass -File .\run_daily.ps1
```

The database is created at `data/dota.duckdb` and the serving copy at `data/serving/dota_serving.duckdb` (neither is committed). Logs go to `logs/`.

### Setting up the semantic layer

```powershell
py -3.12 -m venv .venv-wren
.venv-wren\Scripts\python.exe -m pip install "wrenai[memory,main]"
npx skills add Canner/WrenAI --agent claude-code      # teaches Claude Code how to use Wren (needs Node.js)
.venv\Scripts\python.exe ingestion\refresh_serving_db.py
```

Then, from the repo root, create the Wren profile once and build the model. The profile tells Wren to read the `data/serving` folder:

```powershell
@"
datasource: duckdb
url: $($PWD.Path -replace '\\','/')/data/serving
format: duckdb
"@ | Set-Content "$env:TEMP\wren_conn.yml" -Encoding ascii
.\semantic\wren.ps1 profile add dota_serving --from-file "$env:TEMP\wren_conn.yml" --activate

.\semantic\wren.ps1 context build
.\semantic\wren.ps1 memory index
```

The profile holds a machine-specific path, so it isn't committed. Open Claude Code in the project folder and ask a question.

## Repository layout

```
ingestion/              Python: API client, warehouse helpers, one script per load, serving copy
transform/              dbt project
  models/staging/       staging and base models
  models/intermediate/  the analysis scope
  models/marts/         dimensions and facts
  models/reports/       one table per question
  tests/                singular tests
semantic/               Wren project: models, relationships, business rules
ci/                     raw table definitions for CI
.github/workflows/      CI on pull requests
docs/                   project plan, decisions and findings
run_daily.ps1           the scheduled run
data/, logs/            database, serving copy and run logs (gitignored)
```

## Decisions

Key decisions, with the reasoning, are recorded in [`docs/project_plan.md`](docs/project_plan.md), section 10. For example: full coverage instead of a sample (D4), the 100-pick reliability bar and why it's a fixed count (D3), keeping the live patch in scope but labelled (D12), rate denominators (D13), how CI tests without data (D14), and why the semantic layer reads a serving copy (D16).

## What could come next

- Orchestration with Dagster: the loaders and dbt models as assets in one lineage graph.
- Checking the causes in the findings (nerfs, reworks) against patch notes.
- Player positions, to separate role changes from balance changes in Q3.
- Keeping column descriptions in one place: they're currently copied from the dbt YAML into the Wren models.

## Data source

Match data from the [OpenDota API](https://www.opendota.com/), a free, open-source Dota 2 statistics platform. This project is not affiliated with OpenDota or Valve.
