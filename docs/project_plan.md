# Dota 2 Patch Meta Tracker: Project Plan

## Goal

Build an end-to-end analytics pipeline that shows how each Dota 2 patch changes professional play: which heroes are picked, banned and win; how games are played; how heroes perform; and which items are bought.

Python pulls professional match data from the OpenDota API into DuckDB. dbt Core turns it into a tested star schema and reporting tables. A scheduled run on the local PC keeps it up to date every week; GitHub Actions checks every pull request. A semantic layer (Wren) describes the marts and reports, and an AI agent (Claude Code) answers questions in plain English through it.

**Project status (2027-01-02): complete.** Stages 1 to 12 are done. Optional next steps are in section 9.

Audience: hiring managers and interviewers reviewing the repository, and Dota fans who want to understand the pro meta.

---

## 1. Questions

| # | Question | Main output |
|---|---|---|
| Q1 | How do each hero's pick, ban and win rates change between patches? | `rpt_hero_patch_meta` |
| Q2 | How does gameplay change after a patch: game length, kills, objectives? | `rpt_patch_gameplay` |
| Q3 | How does each hero's performance change after a patch: GPM, kills, deaths, assists? | `rpt_hero_patch_performance` |
| Q4 | Which items are bought most, and when in the game are they bought? | `rpt_item_patch_popularity` |

Team-level and player-level questions are out of scope (no team-strength or player-position data in the models).

The answers are in section 11 (Findings).

---

## 2. Scope and coverage

| Decision | Choice | Reason |
|---|---|---|
| History | Patches from 56 (7.37, released 2024-08-01) onwards, defined by patch ID (`var('first_patch_in_scope')`) | Enough patches to compare change over time; later patches come into scope automatically |
| Match list | Every pro match since 2024-08-01, via `/proMatches` paging, topped up weekly back to a checkpoint | Cheap: about 100 matches per call |
| Match details | **Every eligible match** (full coverage, D4): history backfilled in Stage 11 (37,380 details by 2026-12-20, 0 failures), new matches weekly (D8) | Exact rates for pro play instead of estimates |
| Leagues | Premium and professional tiers only (D2) | Removes lower-level play |
| Game mode | Captains Mode only (D9) | One comparable set of matches for every question |
| Original sample | The Stage 5 sample (1,000 matches per patch, seed 42) is kept in raw and flagged `is_in_original_sample` (4,857 Captains Mode matches in scope) | The Stage 9 findings stay reproducible and can be compared with full coverage |

In-scope matches per finished patch: 7.37 12,173 · 7.38 4,994 · 7.39 11,020 · 7.40 2,515 · 7.41 3,932. Patch 61 is live (about 600 matches by late December 2026) and labelled `is_current`.

---

## 3. Data source: OpenDota API

Free, no API key used. Free tier: about 60 requests per minute and a daily allowance (in practice about 430-590 detail calls on a rate-limited day).

| Endpoint | Returns | Used for |
|---|---|---|
| `/proMatches` | 100 most recent pro matches; page back with `less_than_match_id` | Listing all matches since 2024-08-01 |
| `/matches/{match_id}` | Full detail for one match | Match, players, picks/bans, items, objectives |
| `/constants/heroes` | Every hero (object keyed by hero ID) | Hero dimension |
| `/constants/patch` | Patch names, IDs and release dates | Patch dimension |
| `/constants/items` | Every item, object keyed by internal name; each record includes its numeric `id` | Item dimension |
| `/constants/item_ids` | Object keyed by item ID, mapping to internal name | Cross-check only |
| `/leagues` | Every league with its tier (premium, professional, amateur, excluded) | Filtering the queue and the scope to premium and professional |
| `/teams`, `/proPlayers` | Teams and players | Names only; not central to the questions |

The `/explorer` endpoint (SQL against OpenDota's database) is deliberately not used.

---

## 4. Exploration and build findings

| Topic | Finding |
|---|---|
| File shapes | `pro_matches`, `teams`, `pro_players`, `patches`, `leagues` are lists: one row per record. `heroes` is an object keyed by hero ID and must be reshaped to one row per hero |
| Match detail | One row per match, with many nested lists (players, picks_bans, teamfights, objectives, pauses and more) |
| Patch | Match `patch` is a patch ID (e.g. 60), which maps to a name in `patches.json` (60 = 7.41, released 2026-03-24) |
| Picks and bans | 24 per match (10 picks, 14 bans; 5 picks and 7 bans per side). `team` 0 = Radiant, 1 = Dire: confirmed by matching picked heroes to players' `isRadiant` |
| Player names | `name` comes from OpenDota's pro player register; unregistered players have NULL `name` but have `account_id` and `personaname`. Use `account_id` as the key |
| Kills | Sum of player kills <= team score <= opposing team's deaths. Likely cause: score includes creep/tower kills; deaths include neutrals, Roshan, denies (unverified) |
| Kill log | `kills_log` count matched `kills` for every player except one in match 982 (logged 5, reported 4). Cause not identified |
| League tier | `leagues.json` has `tier`: premium, professional, amateur, excluded |
| Timestamps | `start_time` is a Unix timestamp (UTC); modelled as a plain UTC timestamp named `started_at_utc` |
| Match list (Stage 4) | Backfill reached the 7.37 cutoff. Matches listed per patch: 7.37 16,499; 7.38 7,300; 7.39 17,867; 7.40 7,749; 7.41 9,146 (to 2026-11-12) |
| Sample and details (Stage 5) | First draw (all tiers) loaded 3,628 details; 1,260 were in `excluded`-tier leagues, so the sample was redrawn from premium and professional matches only (D2), same seed 42. Final: 1,000 matches per patch (5,000), all details loaded, 0 failures |
| Parse coverage (Stage 5) | 4,996 of 5,000 (99.9%) parsed. Unparsed matches are kept and flagged `is_parsed = false`; excluded from objective and purchase metrics only |
| Reference staging (Stage 6) | Heroes: object key always equals the inner `id`. Items: `id` unique and never null; 10 entries have no display name, all apparently internal, unreleased or retired. Leagues: about 10,400 in one response; some have a null tier |
| DuckDB memory (Stage 6) | Unnesting with a lateral join carried the whole leagues response onto each of 10,414 rows and ran out of memory (25 GB). Unnesting in the `select` list fixed it. `stg_opendota__matches` needed `json_transform` (parse each document once into a typed struct) |
| Game modes (Stage 6) | Sampled matches by mode: mostly Captains Mode (2); All Pick (1) never records picks/bans; All Draft (22) has player-nominated bans and swaps, not comparable. Some Captains Mode matches have fewer than 14 bans (likely missed bans when a captain runs out of time) |
| Items in matches (Stage 6) | None of the 10 unnamed items appears in final items or purchases. Some final-item IDs are missing from the current item list (likely retired items): 11 on the sample, 93 at full coverage (to investigate). `dim_items` has an 'Unknown item' fallback |
| Patch length (Stage 7) | Days live: 7.37 202, 7.38 92, 7.39 208, 7.40 98, 7.41 252. Match counts scale with patch length |
| Facts (Stage 8) | Players and picks are exactly 10 per match. Player kills never exceed their side's score. No fan-out: every child fact's row count equals its staging source filtered to in-scope matches |
| Player items (Stage 9) | Held-but-never-bought items are neutral items and enchantments, map pickups, Roshan drops, the combined wards item and picked-up Gems; assembled items are recorded as purchases |
| Reports (Stage 9) | Every rate between 0 and 1; contest rate >= pick and ban rates; pick rates sum to exactly 10 per patch; picks, buildings and purchases reconcile with their facts |
| Tormentor data (Stage 9) | Tormentor kills per parsed match: 0.0 in 7.37 and 7.38, then 0.32, 1.59 and 1.25. Most likely OpenDota's parser only began recording `CHAT_MESSAGE_MINIBOSS_KILL` around 7.39. Not comparable across the window |
| Incremental models (Stage 10) | The base model and six match-detail staging models are incremental (`delete+insert` on `match_id`). Incremental and full-refresh builds were identical (`except all` both ways: 0 rows). At full coverage: incremental `dbt build` about 9 s vs full refresh 4 min 40 s (about 30×) |
| Full coverage (Stage 11) | Backlog of about 33,000 detail calls cleared in about two weeks: 37,380 match details, 0 recorded failures |
| New patch (Stage 11) | Patch 61 (released about 2026-11-19) arrived during the backfill. The patch relationships test caught 125 matches with an unknown patch before the reference data knew it and stopped the build; the next reference load fixed it |
| Matches with no draft (Stage 11) | 5 matches return `picks_bans: null` from OpenDota (7929545363, 7929556224, 8330293034, 8395958680, 8866547078; patches 56, 58, 60). They stay in scope (player stats are valid); draft rates divide by matches with a recorded draft (D13) |
| Leagues (Stage 11) | Every league in the match list exists in the leagues table (relationships test passes), so the queue skipped nothing for an unknown league |
| Scope size (Stage 12) | `fct_matches` has 35,356 matches of 37,674 with details in staging: the scope rule (Captains Mode, premium/professional) removes 2,318. Raw `match_details` has 37,681 rows against 37,674 in the base model: the 7 extra are re-fetched matches, and the base model keeps one per match |
| Kills off-by-one (Stage 12) | Match 9161954916 (2026-12-22): Radiant's player kills (10) exceed its score (9), the first failure of the kills-within-score test in about 35,000 matches. An off-by-one like the Stage 3 kill-log mismatch; possibly a reincarnation or clone edge case (unverified). The test stays at warn |
| Serving copy (Stage 12) | The 12 tables Wren reads (dimensions, match-level facts, reports) are 16.5 MB, against 609 MB with the item-level facts (about 28 million rows) and about 3 GB for the full database |
| Semantic layer (Stage 12) | Wren's MDL was generated from the serving copy, with column descriptions copied from the dbt YAML and 19 relationships. Known answers checked through Claude Code (most contested hero per patch, Jakiro 7.40 → 7.41, Radiant win rate, top items, Lone Druid's reliability) |
| Scheduled run (Stage 11) | Task Scheduler's console didn't pass dbt's output to the log; fixed by having dbt write its own log (`--log-path`) and copying its summary line into the run log |
| CI (Stage 11) | `dbt build --empty` against empty raw tables runs every model and 255 tests in about 1 minute on GitHub. Under `--empty`, `ref()`s inside tests return no rows too, so row-count tests are excluded (D14) |
| Rate limits | Repeated 429s even at one call every 2 seconds. The loaders stop cleanly on a sustained rate limit and resume next run |

### Still to check
1. The `kills_log` mismatch (match 982) needs `kills_log` in staging.
2. Lone Druid in 7.40: 3 picks and 5 bans at full coverage, so it **was** available in Captains Mode (the "unavailable" idea is ruled out). Check the 7.40 and 7.41 patch notes for a rework or nerf.
3. Tormentor kills: confirm that `CHAT_MESSAGE_MINIBOSS_KILL` events are exactly 0 in 7.37 and 7.38 (parser change) rather than just rare.
4. The 93 final-inventory item IDs missing from the item list: which IDs, which patches.
5. Jakiro's double cycle (up 7.38, down 7.39, up 7.40, down 7.41) and the other top risers that fell: check against patch notes.
6. Reports pair every current hero with every patch, so heroes released later appear in earlier patches with 0 picks (1-3 per patch). Rates are unaffected (denominators are matches); "heroes in patch" is overstated.
7. Match 9161954916: which heroes were in it (Wraith King, Meepo or Arc Warden would support the reincarnation or clone explanation for the kills off-by-one).

---

## 5. Architecture

```
OpenDota API
     |
     v
Python ingestion  ->  DuckDB raw schema (JSON responses + load metadata)
     |
     v
dbt Core:  staging (views + incremental)  ->  intermediate (scope)  ->  marts (tables)  ->  reports (tables)
     |
     v
     |  refresh_serving_db.py
     v
data/serving/dota_serving.duckdb (read-only copy: dimensions, match-level facts, reports)
     |
     v
Wren semantic layer (semantic/: models, relationships, descriptions, business rules)
     |
     v
Claude Code: answers questions in plain English, with the SQL behind each answer

Weekly: run_daily.ps1 via Windows Task Scheduler (loaders, dbt build, serving copy, dbt source freshness)
Every pull request: GitHub Actions CI (dbt build --empty); branch protection on main
```

Raw layer principles:
- Store each API response unchanged, as JSON, with the load time, the endpoint and the request parameters.
- No transformation during ingestion; all reshaping and unnesting happens in dbt staging.
- Keep every response, so the warehouse can be rebuilt without calling the API again.
- Only the nested data the questions need is modelled; the rest stays in raw.

---

## 6. Data model

### Raw (DuckDB schema `raw_opendota`)

| Table | Grain |
|---|---|
| `pro_matches` | One row per listing page per load |
| `match_details` | One row per match detail response |
| `heroes`, `patches`, `items`, `leagues` | One row per load (whole response as JSON) |
| `match_sample` | One row per sampled match (Stage 5): match ID, patch, sampled at, seed |
| `match_detail_failures` | One row per match that couldn't be fetched (404 and other 4xx) |
| `match_list_checkpoints` | One row per completed match-list run |

### Staging (`stg_opendota__*`)

| Model | Grain |
|---|---|
| `base_opendota__match_details` | One row per match: latest raw response (incremental) |
| `stg_opendota__pro_matches` | One row per match (deduplicated listing) |
| `stg_opendota__match_sample` | One row per sampled match |
| `stg_opendota__matches` | One row per match (incremental) |
| `stg_opendota__match_players` | One row per player per match (incremental) |
| `stg_opendota__match_picks_bans` | One row per pick or ban per match (incremental) |
| `stg_opendota__match_objectives` | One row per objective event per match (incremental) |
| `stg_opendota__player_final_items` | One row per item slot per player per match (incremental) |
| `stg_opendota__player_purchases` | One row per purchase per player per match (incremental) |
| `stg_opendota__heroes`, `__patches`, `__items`, `__leagues` | One row per hero, patch, item, league |

### Intermediate

| Model | Grain | Notes |
|---|---|---|
| `int_matches_in_scope` | One row per in-scope match | Has details, premium/professional league, Captains Mode, `patch_id >= var('first_patch_in_scope')`; `is_in_original_sample` |

### Dimensions

| Model | Grain | Notes |
|---|---|---|
| `dim_heroes` | One row per hero | |
| `dim_patches` | One row per patch | `valid_from_utc`, `valid_to_utc` (half-open, NULL for current), `is_current`, `is_in_scope` (`patch_id >= var('first_patch_in_scope')`), `previous_patch_id`, `days_live` |
| `dim_items` | One row per item ID (known items plus IDs seen in matches) | Name (with fallbacks), cost, is_recipe, is_known |
| `dim_date` | One row per day | From 2024-08-01; calendar attributes and the patch live that day |

### Facts

| Model | Grain | Measures |
|---|---|---|
| `fct_matches` | One row per match | Duration, winner, total kills, patch, league ID, name and tier, `is_parsed`, `is_in_original_sample` |
| `fct_picks_bans` | One row per pick or ban | Hero, side, order, is_pick, won (for picks) |
| `fct_player_match_stats` | One row per player per match | Kills, deaths, assists, GPM, XPM, damage, net worth |
| `fct_player_final_items` | One row per item per player per match | Item, slot |
| `fct_item_purchases` | One row per purchase | Item, purchase time (seconds into the game) |
| `fct_match_objectives` | One row per objective event | Type, time, side |
| `fct_match_objective_summary` | One row per parsed match (building block) | First blood and first tower minutes; building, Roshan and Tormentor counts |
| `fct_player_match_items` | One row per player per match per item bought or held at the end (building block) | Purchase count, first purchase minute, is_in_final_inventory |

### Reporting

| Model | Grain | Answers |
|---|---|---|
| `rpt_hero_patch_meta` | One row per hero per patch | Q1 |
| `rpt_patch_gameplay` | One row per patch | Q2 |
| `rpt_hero_patch_performance` | One row per hero per patch | Q3 |
| `rpt_item_patch_popularity` | One row per item per patch | Q4 |

### Fan-out risks
- Picks/bans and player stats both have many rows per match; join on match and hero, or aggregate first.
- Purchases are many per player; aggregate before joining to player stats.
- Match-level measures (duration) must not be summed from player-level or item-level tables.

---

## 7. Metric definitions

All metrics are per patch, over in-scope matches.

| Metric | Definition |
|---|---|
| Matches in patch (draft rates) | Distinct in-scope matches in patch P **with a recorded draft** (D13) |
| Pick rate | Matches where the hero was picked / matches in patch |
| Ban rate | Matches where the hero was banned / matches in patch |
| Contest rate | Matches where the hero was picked or banned / matches in patch |
| Win rate | Picks where the picking side won / picks |
| Average game length | Mean match duration in minutes |
| Kills per minute | Total kills / total match minutes (ratio of sums), where total kills = radiant_score + dire_score |
| Hero GPM, kills, deaths, assists | Mean per player-match on that hero |
| Item purchase rate | Player-matches that bought the item / player-matches |
| Typical purchase time | Median purchase time in minutes |
| Change vs previous patch | This patch's value minus the previous patch's |
| Reliability | Hero win rate and performance flagged unreliable below 100 picks (`var('min_reliable_picks')`); their changes shown only when reliable in both patches (D3) |

---

## 8. Testing plan

| Layer | Tests |
|---|---|
| Sources | Freshness on `match_details.loaded_at` (warn 8 days, error 15: one or two missed weekly runs); not_null on IDs |
| Staging | unique + not_null on each grain key; composite uniqueness; accepted_values for side, game mode, league tier; relationships to the reference models (patch at error severity, league and item at warn) |
| Scope | `int_matches_in_scope`: unique match_id; `is_in_original_sample` not null |
| Facts | Grain uniqueness; relationships to every dimension; exactly 10 player rows per match; Captains Mode draft shape for recorded drafts (10 picks, 5 per side, at most 14 bans); warn on matches with no draft; player kills within team score; every **finished** in-scope patch has at least 2,000 matches |
| Dimensions | Patch windows have no gaps or overlaps; one current patch; one row per day |
| Reporting | Rates between 0 and 1; contest rate >= pick rate and >= ban rate; pick rates sum to 10 per patch; picks, buildings and purchases reconcile to their facts |
| CI | Every model and test except row-count tests (`at_least_one`, tag `needs_data`) runs against empty data on every pull request |

---

## 9. Build order

Each stage on its own Git branch, merged with a pull request.

| Stage | Deliverable |
|---|---|
| 1 | Setup (done) |
| 2 | Project plan (done) |
| 3 | Explore the API (done) |
| 4 | Ingestion part 1: reference data and the full match list since 2024-08-01 (done) |
| 5 | Ingestion part 2: sample and match details, rate limiting, retries, resumable (done) |
| 6 | dbt sources and staging, including JSON unnesting, with tests (done) |
| 7 | Dimensions (done) |
| 8 | Facts (done) |
| 9 | Reporting models (Q1-Q4) and semantic-layer building blocks (D11) (done) |
| 10 | Incremental models for the expensive JSON parsing, proven equal to a full refresh (done) |
| 11 | Full coverage and automation (done): eligible-match queue and backfill (A), weekly scheduled run with logs and freshness (C), scope and tests for growing data and new patches (B), CI on pull requests with branch protection (D); findings refreshed on full coverage. Part E (Dagster) optional, deferred |
| 12 | (done) Semantic layer and AI chatbot (D5): a read-only serving copy refreshed by the weekly run (D16); a Wren project (`semantic/`) with 12 models, 19 relationships, descriptions from the dbt YAML and business rules; Claude Code answers through it. README and plan updated with the final state |

Optional next steps (not planned):
- Part E: orchestration with Dagster (loaders and dbt models as assets in one lineage graph).
- Checking the causes in the findings against patch notes (section 4, still to check).
- Player positions, to separate role changes from balance changes in Q3.
- One source for column descriptions (currently copied from the dbt YAML into `semantic/models`; re-sync after changes).

---

## 10. Decisions

| # | Decision | Status |
|---|---|---|
| D1 | History window | Patches from 56 (7.37, 2024-08-01); later patches in scope automatically (`var('first_patch_in_scope')`) |
| D2 | Leagues | Premium and professional only (revised 2026-11-17 after 1,260 of 3,628 sampled details were in `excluded` leagues) |
| D3 | Reliability threshold for hero win rate and performance | **Revised 2026-12-28: 100 picks** (`var('min_reliable_picks')`), was 20. At 100 picks the 95% margin of error on a win rate is at most about ±10 points (worst case 50%: 1.96 × √(0.25/100)); at 20 it was ±22. Fixed count rather than a share of the patch, because precision depends on the number of games, not the patch size. Win rate and performance are shown with `is_reliable` = false below the bar; their changes are NULL unless reliable in both patches. Pick, ban and contest rates are never gated. Result: reliable hero-patches 123 / 106 / 125 / 73 / 92 for 7.37-7.41. Considered and not used: margin-of-error columns and significance flags (more than this project needs) |
| D4 | Coverage | Revised 2026-12-06, done 2026-12-20: full coverage of every eligible match, history included. The original sample is kept and flagged (`is_in_original_sample`) |
| D5 | Presentation layer | A semantic layer plus an AI chatbot instead of a dashboard (revised 2026-12-03). **Resolved 2026-12-28: Wren AI** (Apache 2.0), its agent-driven CLI (`pip install wrenai`, no Docker) in its own virtual environment (`.venv-wren`), with **Claude Code** as the chatbot (included in the Claude Pro plan). Considered: MetricFlow (dbt-native and the strongest for interviews, but the local chatbot connection would be custom work) and anfra (closest to the goal, with governed metrics and agent-built apps, but very new and with metrics outside dbt). Wren was chosen for its semantic model imported from the dbt project, its business-rules layer and a setup that runs on Windows without Docker. Only the Wren discovery skill was installed; a flagged third-party helper skill (`find-skills`) was not |
| D6 | Where the database lives for scheduled runs | **Confirmed in Stage 11:** the local PC (Windows Task Scheduler), where the DuckDB file lives; GitHub Actions only runs CI against an empty database. Alternatives: MotherDuck, or caching the file in GitHub Actions |
| D7 | Player SCD Type 2 dimension | Deferred: not needed by the chosen questions |
| D8 | New matches | **Revised 2026-12-21: every new eligible match, loaded weekly** (was daily). Reports are up to a week behind, fine for a meta that changes per patch; the loaders cope with any gap |
| D9 | Game mode | Captains Mode only (`game_mode = 2`), applied in `int_matches_in_scope` |
| D10 | History of hero and item attributes | Deferred: dimensions are Type 1. Raw keeps every load from 2026-11-12, so a snapshot could build history later |
| D11 | Stage 9 table design | Tables serve both the reports and the Stage 12 semantic layer: single-column keys, a time dimension, shared entity names, counts and sums beside every rate |
| D12 | The live patch | Decided 2026-12-20: stays in scope, labelled by `dim_patches.is_current`. Tests and comparisons that need complete data filter on it (e.g. the per-patch minimum checks finished patches only); it is not excluded |
| D13 | Rate denominators | Decided 2026-12-21: a rate divides by the rows where the measured thing was recorded. Draft rates divide by matches with a recorded draft (`count(distinct match_id)` from `fct_picks_bans`), so the 5 draftless matches don't understate them |
| D14 | CI | Decided 2026-12-22: `dbt build --empty` on every pull request against empty raw tables created from an exported schema (`ci/raw_schema.sql`); database path and memory from environment variables; row-count tests excluded (`test_name:at_least_one`, tag `needs_data`); branch protection requires the check and a pull request for every change |
| D16 | What the semantic layer reads | Decided 2026-12-28: a read-only **serving copy**, `data/serving/dota_serving.duckdb`, refreshed by `refresh_serving_db.py` after `dbt build` in the weekly run. It holds 12 tables (four dimensions, four match-level facts, four reports); the item-level facts (about 28 million rows) are left out because `rpt_item_patch_popularity` covers item questions. Built in a temporary file outside the folder and swapped in. Its own folder because Wren opens every `.duckdb` file in the folder its profile points at. Reasons: no lock conflicts with the weekly run, the agent only sees clean and tested tables, and a fixed list means a new mart reaches the chatbot only when chosen. The Wren profile (machine-specific path) is not committed |
| D15 | Shared rules as project variables | `first_patch_in_scope` (56) and `min_reliable_picks` (100) in `dbt_project.yml`, so each rule lives in one place and no intermediate model depends on a mart |

---

## 11. Findings (full coverage, refreshed 2026-12-28)

Over every Captains Mode match in premium and professional leagues: 12,173 / 4,994 / 11,020 / 2,515 / 3,932 matches for 7.37-7.41 (finished patches). Each finding is compared with the Stage 9 answer from the original sample (about 970 matches per patch).

**Summary: the sample got every headline right.** Large effects (hero meta swings of 40-80 points, gameplay trends, item changes) held to within a few points. Full coverage corrected small effects the sample couldn't see (the Radiant advantage) and extreme values from tiny samples (regression to the mean).

### Q1: hero meta

| Patch | Most contested hero |
|---|---|
| 7.37 | Dragon Knight |
| 7.38 | Tiny |
| 7.39 | Queen of Pain |
| 7.40 | Jakiro |
| 7.41 | Lone Druid |

Same heroes as the sample, with essentially the same rates (sample: 54.9%, 67.6%, 71.1%, 86.5%, 69.3%).

- **The balance cycle holds and is common.** Jakiro +55.1 points in 7.40, then −77.3 in 7.41 (sample +55 / −79); Shadow Demon +52.3 / −56.5; Tinker +44.3 in 7.38 / −46.3; Ancient Apparition +54.6 / −41.7. Of the 30 top-10 risers per patch (7.38-7.40), 16 were top-10 fallers one patch later. Jakiro went through the cycle twice (up 7.38, down 7.39, up 7.40, down 7.41). Consistent with nerfs after dominant patches; a falling hero can also be countered, so causes need patch notes.
- **"Ban it, don't play it":** Lone Druid in 7.41 banned 58.2%, picked 9.6%, won 59.8% of 376 games (sample: 66.0% of 103, which regressed toward typical with more games). Tinker in 7.38 banned 47.7%, picked 11.3%.
- **Lone Druid in 7.40** had 3 picks and 5 bans (the sample had none): available but ignored.
- **Hoodwink in 7.41:** 41.5% pick rate, 25.6% ban rate (sample 41.1% / 24.9%).
- **Phantom Assassin** fell from 17.9% picked in 7.38 to 1.4% in 7.39.
- **Reliability:** heroes under 20 picks fell from 6 / 22 / 18 / 21 / 29 (sample) to 4 / 5 / 2 / 7 / 4; median picks per hero 740 / 278 / 711 / 135 / 262. D3 raised to 100 picks as a result.

### Q2: gameplay

| Patch | Avg length | Median length | Kills per minute | Kills per game | Radiant win rate (95% range) | Roshan per match | Roshan per 100 min |
|---|---|---|---|---|---|---|---|
| 7.37 | 33.6 min | 32.3 min | 1.71 | 57.5 | 51.2% (50.4-52.1) | 1.37 | 4.06 |
| 7.38 | 35.1 min | 33.6 min | 1.68 | 58.9 | 52.4% (51.0-53.8) | 1.48 | 4.22 |
| 7.39 | 35.7 min | 34.1 min | 1.66 | 59.2 | 52.3% (51.4-53.3) | 1.52 | 4.26 |
| 7.40 | 37.0 min | 36.2 min | 1.42 | 52.6 | 53.5% (51.5-55.4) | 1.86 | 5.01 |
| 7.41 | 40.6 min | 39.5 min | 1.34 | 54.6 | 52.8% (51.2-54.4) | 1.95 | 4.79 |

- **Games got longer in every patch:** +7.0 minutes on average (+21%) from 7.37 to 7.41; the median moved the same way (sample: +7.3).
- **Kills per minute fell 22%,** while kills per game stayed roughly flat: the same fighting spread over longer games.
- **Roshan kills rose** per match and per minute.
- **The early game didn't change:** first blood at about 1.4-1.6 minutes, the first tower at about 10 minutes.
- **Correction: Radiant has a real advantage.** Radiant won 51.2% to 53.5% in every patch, and 50% is outside the 95% range in all five. The sample (about ±3 points of margin) called side balance "within chance"; its 7.40 figure (49.4%) was an unlucky draw (full data: 53.5%). The data can't say whether this is the map or side selection (in Captains Mode one team chooses its side, so stronger teams choosing Radiant would look the same).
- **Tormentor kills are not comparable** across the window (section 4).

### Q3: hero performance

- **Reliable movers hold:** Tiny +198 GPM in 7.41 (739 games; sample +196), Snapfire +197 (7.41, 431; +190), Necrophos +198 (7.41, 452; +175), Windranger −168 (7.38, 971; −161), Weaver −138 (7.38, 654; −134). Necrophos doesn't appear among the reliable changes because it had fewer than 100 games in 7.40.
- **Regression to the mean, measured:** of the sample's 20 most extreme GPM changes, those based on 25 or more sample games mostly held (Naga Siren 7.40 +258 → +186; Phantom Lancer 7.41 +238 → +217; Io +202 → +211); those on under 15 games disappeared (Meepo 7.40 −162 → +11; Phantom Lancer 7.38 +158 → +31; Alchemist 7.40 +154 → 0; Chaos Knight 7.41 −149 → +6). Whether a change is noise depends on its size compared with the noise, not only on the number of games.
- **Naga Siren's KDA swing was noise** (full data: up in both 7.40 and 7.41); **Lifestealer's** held (+0.93 in 7.40, −1.46 in 7.41 on 359 games).
- **7 of the 10 biggest GPM risers are in 7.41,** when games were 3.6 minutes longer: part of each rise is likely patch-wide. A fairer comparison would subtract the patch's average GPM change.
- **GPM depends on role:** the data has no player positions, so role changes and balance changes are mixed.

### Q4: items

- **The top 10 by purchase rate barely changed:** Boots of Speed, Tango, Iron Branch, Magic Stick, Magic Wand, Town Portal Scroll, Observer and Sentry Wards and Clarity in every patch; Circlet in 7.37 only, replaced by Staff of Wizardry from 7.38. Town Portal Scroll climbed from 6th to 3rd.
- **Clarity rose steadily** from 52.3% of players in 7.37 to 70.4% in 7.41; Town Portal Scrolls from 77.9% to 87.0%; Faerie Fire from 27.6% to 54.6%.
- **Biggest changes:** Faerie Fire +19.6 points (7.41), Aghanim's Shard +14.1 (7.41), Ring of Health +12.3 (7.40), Ring of Regen +9.5 (7.40); Cloak −10.9 (7.41), Circlet −9.6 and Bracer −8.4 (7.38). All within about 0.6 points of the sample.
- **Correction: the rings were a one-patch spike.** Ring of Health (22.4% → 15.8%) and Ring of Regen (24.7% → 17.0%) fell back in 7.41; only Clarity and Faerie Fire rose steadily alongside longer games. Ring of Health is also bought earlier (minute 27.6 in 7.37, 20.2 in 7.41).
- **Correction: Ogre Axe** (51-58%) is just outside the top 10; Staff of Wizardry is in it from 7.38. Both are bought around minute 20.
- **Items added or removed by patches** (e.g. Orb of Frost from 0% to 10.7% in 7.38) reflect availability, not preference; `dim_items` has only the current item list (D10).

### Limitations
- No player positions, so GPM and KDA changes mix role changes with balance changes.
- No team strength, so the Radiant advantage can't be split into map and side selection.
- Item costs and availability are current, not per patch (D10).
- Tormentor kills are missing from early parsed data.
- Causes (nerfs, buffs, reworks) are inferred from the data, not checked against patch notes.
- Patch 61 is live; its numbers are provisional.
