# Dota 2 Patch Meta Tracker: Project Plan

## Goal

Build an end-to-end analytics pipeline that shows how each Dota 2 patch changes professional play: which heroes are picked, banned and win; how games are played; how heroes perform; and which items are bought.

Python pulls professional match data from the OpenDota API into DuckDB. dbt Core turns it into a tested star schema and reporting tables. GitHub Actions keeps it up to date.

Audience: hiring managers and interviewers reviewing the repository, and Dota fans who want to understand the pro meta.

---

## 1. Questions

| # | Question | Main output |
|---|---|---|
| Q1 | How do each hero's pick, ban and win rates change between patches? | `rpt_hero_patch_meta` |
| Q2 | How does gameplay change after a patch: game length, kills, objectives? | `rpt_patch_gameplay` |
| Q3 | How does each hero's performance change after a patch: GPM, kills, deaths, assists? | `rpt_hero_patch_performance` |
| Q4 | Which items are bought most, and when in the game are they bought? | `rpt_item_patch_popularity` |

Team-level and player-level questions are out of scope: sampling (section 2) leaves too few matches per team per patch for reliable results.

The answers are in section 11 (Findings).

---

## 2. Scope and sampling

| Decision | Choice | Reason |
|---|---|---|
| History | Patches 56 (7.37, released 2024-08-01) to 60 (7.41, current): five complete patches, defined by patch ID | Enough patches to compare change over time; every patch is covered from its release |
| Match list | Every pro match since 2024-08-01, via `/proMatches` paging | Cheap: about 100 matches per call, so hundreds of calls in total |
| Match details (history) | A fixed random sample per patch (size decided after counting matches per patch) | Detail is one call per match; the full history would take weeks on the free limit |
| Match details (new matches) | Every match, collected daily | About 45 matches a day, well within the limit |
| Leagues | Premium and professional tiers only, filtered before sampling using `/leagues` | Of the first 3,628 sampled details, 1,260 were in `excluded`-tier leagues (lower-level play); amateur and excluded tiers are removed |

Sampling rules:
- Stratified by patch, so every patch gets the same number of matches regardless of how long it ran.
- Reproducible: fixed random seed; sampled match IDs stored in a table with patch and sampled date.
- Every rate in the reports shows the number of matches it is based on.
- The method and its effect on precision are documented in the README.

---

## 3. Data source: OpenDota API

Free, no API key required. Free tier: about 60 requests per minute and 2,000 per day.

| Endpoint | Returns | Used for |
|---|---|---|
| `/proMatches` | 100 most recent pro matches; page back with `less_than_match_id` | Listing all matches since 2024-08-01 |
| `/matches/{match_id}` | Full detail for one match | Match, players, picks/bans, items, objectives |
| `/constants/heroes` | Every hero (object keyed by hero ID) | Hero dimension |
| `/constants/patch` | Patch names, IDs and release dates | Patch dimension |
| `/constants/items` | Every item, object keyed by internal name; each record includes its numeric `id` | Item dimension |
| `/constants/item_ids` | Object keyed by item ID, mapping to internal name | Cross-check only |
| `/leagues` | Every league with its tier (premium, professional, amateur, excluded) | Filtering the match list to premium and professional before sampling |
| `/teams`, `/proPlayers` | Teams and players | Names only; not central to the questions |

The `/explorer` endpoint (SQL against OpenDota's database) is deliberately not used.

---

## 4. Exploration findings (Stage 3)

| Topic | Finding |
|---|---|
| File shapes | `pro_matches`, `teams`, `pro_players`, `patches`, `leagues` are lists: one row per record. `heroes` is an object keyed by hero ID and must be reshaped to one row per hero |
| Match detail | One row per match, with many nested lists (players, picks_bans, teamfights, objectives, pauses and more) |
| Volume | About 45 pro matches a day (two-day sample; varies with tournaments) |
| Patch | Match `patch` is a patch ID (e.g. 60), which maps to a name in `patches.json` (60 = 7.41, released 2026-03-24) |
| Picks and bans | 24 per match (10 picks, 14 bans; 5 picks and 7 bans per side); never NULL in the samples. `team` 0 = Radiant, 1 = Dire: confirmed by matching picked heroes to players' `isRadiant` (30 of 30) |
| Player names | `name` comes from OpenDota's pro player register; unregistered players have NULL `name` but have `account_id` and `personaname`. Use `account_id` as the key |
| Kills | In all 3 sampled matches: sum of player kills <= team score <= opposing team's deaths. Likely cause: score includes creep/tower kills; deaths include neutrals, Roshan, denies (unverified) |
| Kill log | `kills_log` count matched `kills` for every player except one in match 982 (logged 5, reported 4). Cause not yet identified (possibly reincarnation, a hero copy or a deny) |
| Sides | `isRadiant` on each player (also `team_number` and `player_slot`) |
| League tier | `leagues.json` has `tier`: premium, professional, amateur, excluded. All 100 sampled matches were professional |
| Timestamps | `start_time` is a Unix timestamp (UTC); model as a plain UTC timestamp named `started_at_utc` |
| Patches in scope | 56 (7.37, 2024-08-01) to 60 (7.41, 2026-03-24, current) |
| Match list (Stage 4) | Backfill reached the 7.37 cutoff. Matches listed per patch (before deduplication check): 7.37 16,499; 7.38 7,300; 7.39 17,867; 7.40 7,749; 7.41 9,146 (to 2026-11-12) |
| Sample and details (Stage 5) | First draw (all tiers) loaded 3,628 details; 1,260 were in `excluded`-tier leagues, so the sample was redrawn from premium and professional matches only (D2), same seed 42. Every patch had over 1,000 eligible matches and no listed match had a league missing from `/leagues`. The redraw kept all 2,368 premium/professional matches already loaded, so only 2,632 more calls were needed. Final: 1,000 matches per patch (5,000), all details loaded, 0 failures. The 1,260 excluded-tier details stay in raw but are outside the sample |
| Parse coverage (Stage 5) | 4,996 of 5,000 (99.9%) parsed. 4 unparsed matches have no objectives or purchase logs: 8039416089 (7.37), 8219464376 (7.38), 9076183783 (7.41), 9080884982 (7.41). Kept and flagged `is_parsed = false`; excluded from objective and purchase metrics only. The two old ones likely have expired replays; the two recent ones may simply not have been parsed yet |
| Patch agreement (Stage 5) | Every sampled match's own `patch` field agrees with the patch assigned by date window |
| Reference staging (Stage 6) | Heroes: object key always equals the inner `id` (use `id`). Items: `id` unique and never null; 10 entries have no display name, all apparently internal, unreleased or retired (`bottomless_chalice`, `caster_rapier`, `greater_mango`, `horizon`, `mechanical_arm`, `miniboss_minion_summoner`, `super_blink`, 3 recipes); usage checked in Task 6. Leagues: 10,414 in one response; some have a null tier (none of the listed matches are in those leagues) |
| DuckDB memory (Stage 6) | Unnesting with a lateral join (`from t, unnest(t.response::json[])`) carried the whole leagues response onto each of 10,414 rows and ran out of memory (25 GB). Unnesting in the `select` list fixed it. All match-detail models unnest in the `select` list |
| Game modes (Stage 6) | Sampled matches by mode: Captains Mode (2) 990 / 941 / 966 / 994 / 966 for 7.37-7.41; All Pick (1) 80 in total; All Draft (22) 63 in total (43 in 7.38). All Pick matches never record picks/bans (all 85 matches without picks/bans are mode 1). All Draft matches have player-nominated bans and 11-12 picks (swaps), so their draft data is not comparable. 30 Captains Mode matches have fewer than 14 bans, mostly 10 picks + 13 bans (likely missed bans when a captain runs out of time) |
| Match staging (Stage 6) | 6,260 matches with details; `stg_opendota__matches` builds in about 3.5 s with `json_transform`. Every match has exactly 10 players. No player has a null `account_id` |
| Items in matches (Stage 6) | None of the 10 unnamed items appears in final items or purchases, so null item names can't reach a report. Every purchased `item_key` exists in the current item list. 11 final-item rows (IDs 159, 597, 1807, mostly backpack slots, all in 7.37-7.38 or outside the sample) have IDs missing from the current list: likely retired items. `dim_items` needs an 'Unknown item' fallback (Stage 7) |
| Staging build (Stage 6) | 13 models (6 views: reference and list models; 7 tables: base and match-detail models) and 72 tests build in about 30 s. Expected warnings only: 10 null item names, 11 unknown final-item IDs |
| Dimensions (Stage 7) | `dim_items`: 504 items, 3 unknown (retired IDs), 85 recipes. `dim_date`: 853 days (2024-08-01 to 2026-12-01). Every hero and item ID used in staging exists in the dimensions |
| Patch length (Stage 7) | Days live: 7.37 202, 7.38 92, 7.39 208, 7.40 98, 7.41 252 (still current). Listed matches per day: about 80-86 for 7.37-7.40, so match counts scale with patch length (the reason the sample is stratified). 7.41 is about 39 a day (9,146 listed in its first 233 days): roughly half the earlier rate, cause unknown (fewer tournaments, or recent matches listed late) |
| Matches fact (Stage 8) | `fct_matches` per patch equals the Captains Mode sample exactly: 990 / 941 / 966 / 994 / 966. Matches with at least one side not a registered team (null team ID and name): 64 / 65 / 46 / 137 / 44 (4.6% to 13.8%; 7.40 highest). No effect on the questions (teams out of scope), but a team breakdown would leave these out |
| Facts (Stage 8) | Players and picks are exactly 10 per match (48,570 each). Bans per match: 14 in 4,830 matches, 13 in 26, 12 in 1 (missed bans). Only the 4 unparsed matches (all Captains Mode, so in scope) have no purchases or objectives. Player kills never exceed their side's score in any of the 4,857 matches (warn-level test, 0 results). 18 matches last under 10 minutes; all have more than 10 kills, consistent with early surrenders, so they are kept. No fan-out: every child fact's row count equals its staging source filtered to in-scope matches. `dbt build` passes with only the two known staging warnings |
| Player items (Stage 9) | `fct_player_match_items`: 1,296,830 rows bought (all with a first-purchase time) and 101,911 held but never bought (no time); no other combination. Held-not-bought items are neutral items and enchantments, map pickups (Healing Lotus), Roshan drops (Roshan's Banner), the combined Observer and Sentry Wards item (merged in the inventory) and Gems picked up from a dead carrier. No major completed items appear there, so assembled items are recorded as purchases. Neutral items can't be bought, so they only affect end-inventory rates |
| Reports (Stage 9) | All four reports build and pass: every rate between 0 and 1; contest rate >= pick and ban rates; pick rates sum to exactly 10 per patch; report picks reconcile with `fct_picks_bans`; summary buildings reconcile with objective events; purchases reconcile from `fct_item_purchases` through to the Q4 report. The top 5 contested heroes in every patch have 91+ picks, so their win rates are reliable |
| Tormentor data (Stage 9) | Tormentor kills per parsed match: 0.0 in 7.37 and 7.38, then 0.32, 1.59 and 1.25. Tormentors existed throughout, so the zeros most likely mean OpenDota's parser only began recording `CHAT_MESSAGE_MINIBOSS_KILL` around 7.39. Tormentor measures are not comparable across the window; treat them as reliable from 7.40 (unverified) |
| Incremental models (Stage 10) | The base model and six match-detail staging models are incremental (`delete+insert` on `match_id`, `>=` the newest `loaded_at_utc` already processed). Base model: 30 s full build vs 0.28 s incremental with no new data; the base model and everything downstream: 36 s vs 3.55 s. Re-fetching the 4 unparsed sampled matches added a second raw response for each; the base model kept exactly one (the newer) and every grain test passed. All 4 were still unparsed (OpenDota parses replays on request and many parse attempts fail; the old replays are likely unavailable). Incremental and full-refresh builds were identical for all seven models (`except all` in both directions: 0 rows) |
| Rate limits | Response headers report 60 calls per minute and a daily allowance above 2,700. Repeated 429s occurred during the backfill even at one call every 2 seconds; the resumable design allowed it to finish over several runs |
| Parsing | All 10 sampled (recent) matches have `objectives` and `teamfights`; all players have a non-empty `purchase_log`. Coverage for older matches to be measured in Stage 5 |
| Objectives | Each event has time, type, key, player_slot and a slot for the victim |
| Items | Inventory (`item_0`-`item_5`, backpack slots, `item_neutral`) holds item IDs. `items.json` is keyed by internal name and each record has its `id`; `item_ids.json` maps ID to name |
| Purchase log | Each purchase has `time` (seconds; can be negative), `key` (internal item name, joins to `items.json` keys) and `charges` (populated for 16 of 4,643 sampled purchases, about 0.3%; left out of staging (decided in Stage 6): Q4 counts purchases, not units; still available in raw if needed) |

### Still to check
1. ~~Recheck the kills relationships~~ Done (Stage 8): player kills <= team score in all 4,857 in-scope matches. The `kills_log` mismatch (match 982) is still open; it needs `kills_log` in staging.
2. ~~Parse coverage across the full sample~~ Done (Stage 5): 99.9%, 4 unparsed matches.
3. ~~Does `/proMatches` paging reach back to 2024-08-01?~~ Done (Stage 4): yes.
4. Lone Druid had no picks or bans at all in 7.40, then was the most contested hero in 7.41: check the 7.40 and 7.41 patch notes (unavailable in Captains Mode, or reworked?).
5. Tormentor kills: confirm that `CHAT_MESSAGE_MINIBOSS_KILL` events are exactly 0 in 7.37 and 7.38 (parser change) rather than just rare.

---

## 5. Architecture

```
OpenDota API
     |
     v
Python ingestion  ->  DuckDB raw schema (JSON responses + load metadata)
     |
     v
dbt Core:  staging (views)  ->  intermediate  ->  marts (tables)  ->  reporting (tables)
     |
     v
GitHub Actions: scheduled ingestion + dbt build
```

Raw layer principles:
- Store each API response unchanged, as JSON, with `_loaded_at`, the endpoint and the request parameters.
- No transformation during ingestion; all reshaping and unnesting happens in dbt staging.
- Keep every response, so the warehouse can be rebuilt without calling the API again.
- Only the nested data the questions need is modelled; the rest stays in raw.

---

## 6. Data model

### Raw (DuckDB schema `raw_opendota`)

| Table | Grain |
|---|---|
| `pro_matches` | One row per match per listing call |
| `match_details` | One row per match detail response |
| `heroes`, `patches`, `items`, `leagues` | One row per load (whole response as JSON) |
| `match_sample` | One row per sampled match: match ID, patch, sampled at, seed |

### Staging (views, `stg_opendota__*`)

| Model | Grain |
|---|---|
| `base_opendota__match_details` | One row per match: latest raw response (deduplicated once, used by every match-detail model) |
| `stg_opendota__pro_matches` | One row per match (deduplicated listing) |
| `stg_opendota__match_sample` | One row per sampled match |
| `stg_opendota__matches` | One row per match |
| `stg_opendota__match_players` | One row per player per match |
| `stg_opendota__match_picks_bans` | One row per pick or ban per match |
| `stg_opendota__match_objectives` | One row per objective event per match (if available) |
| `stg_opendota__player_final_items` | One row per item slot per player per match |
| `stg_opendota__player_purchases` | One row per purchase per player per match (if available) |
| `stg_opendota__heroes` | One row per hero |
| `stg_opendota__patches` | One row per patch |
| `stg_opendota__items` | One row per item |
| `stg_opendota__leagues` | One row per league |

### Dimensions

| Model | Grain | Notes |
|---|---|---|
| `dim_heroes` | One row per hero | |
| `dim_patches` | One row per patch | `valid_from_utc` = release, `valid_to_utc` = next release (half-open, NULL for current), `is_current`, `is_in_scope`, `previous_patch_id`, `days_live` |
| `dim_items` | One row per item ID (known items plus IDs seen in matches but missing from the item list) | Name (with fallbacks), cost, is_recipe, is_known |
| `dim_date` | One row per day | From 2024-08-01; calendar attributes and the patch live that day |

### Facts

| Model | Grain | Measures |
|---|---|---|
| `fct_matches` | One row per match | Duration, winner, total kills, patch, league ID, name and tier (from the match detail's `league` struct) |
| `fct_picks_bans` | One row per pick or ban | Hero, side, order, is_pick, won (for picks) |
| `fct_player_match_stats` | One row per player per match | Kills, deaths, assists, GPM, XPM, damage, net worth |
| `fct_player_final_items` | One row per item per player per match | Item, slot |
| `fct_item_purchases` | One row per purchase | Item, purchase time (seconds into the game) |
| `fct_match_objectives` | One row per objective event | Type, time, side |
| `fct_match_objective_summary` | One row per parsed match (Stage 9 building block) | First blood and first tower minutes; building, Roshan and Tormentor counts |
| `fct_player_match_items` | One row per player per match per item bought or held at the end (Stage 9 building block) | Purchase count, first purchase minute, is_in_final_inventory |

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

All metrics are per patch, over sampled matches in scope.

| Metric | Definition |
|---|---|
| Matches in patch | Distinct sampled matches whose patch is P |
| Pick rate | Matches where the hero was picked / matches in patch |
| Ban rate | Matches where the hero was banned / matches in patch |
| Contest rate | Matches where the hero was picked or banned / matches in patch |
| Win rate | Picks where the picking side won / picks |
| Average game length | Mean match duration in minutes |
| Kills per minute | Total kills / total match minutes, where total kills = radiant_score + dire_score (includes creep and tower kills; can exceed the sum of player kills) |
| Hero GPM, kills, deaths, assists | Mean per player-match on that hero |
| Item purchase rate | Player-matches that bought the item / player-matches |
| Typical purchase time | Median purchase time in minutes |
| Change vs previous patch | This patch's value minus the previous patch's |
| Minimum sample | Hero win rate and performance flagged unreliable below 20 picks; their changes shown only when reliable in both patches (D3) |

---

## 8. Testing plan

| Layer | Tests |
|---|---|
| Sources | Freshness on `match_details._loaded_at`; not_null on IDs |
| Staging | unique + not_null on each grain key; composite uniqueness (match + player slot, match + pick order); accepted_values for side, is_pick, league tier (premium, professional; warn otherwise) |
| Facts | Grain uniqueness; relationships to every dimension; exactly 10 player rows per match, 5 per side; 24 picks/bans per match (warn if different); warn if player kills > team score or team score > opposing deaths; warn if a player's kills_log differs from kills by more than 1 |
| Dimensions | Patch windows have no gaps or overlaps; one current patch |
| Sample | Sampled matches per patch equal the target; every sampled match has detail loaded; warn if the share of parsed matches (objectives and purchase logs present) falls below a threshold |
| Reporting | Rates between 0 and 1; contest rate >= pick rate and >= ban rate; pick counts reconcile to `fct_picks_bans` |

---

## 9. Build order

Each stage on its own Git branch, merged with a pull request.

| Stage | Deliverable |
|---|---|
| 1 | Setup (done) |
| 2 | Project plan (done) |
| 3 | Explore the API: answer the open checks in section 4 (done) |
| 4 | Ingestion part 1: reference data (heroes, patches, items) and the full match list since 2024-08-01, with paging, into DuckDB raw (done) |
| 5 | Ingestion part 2: count matches per patch, draw the sample, fetch match details (rate limiting, retries, resumable) (done; daily collection of new matches moved to Stage 11, see D8) |
| 6 | dbt sources and staging, including JSON unnesting, with tests (done) |
| 7 | Dimensions (done) |
| 8 | Facts (done) |
| 9 | Reporting models (Q1-Q4) and semantic-layer building blocks: tables with single-column keys, a time dimension, consistent entity names and stored counts, so Stage 12 can define metrics on them without rebuilding (D11) (done; findings in section 11) |
| 10 | (done) Incremental models: the base model and the six match-detail staging models (the expensive JSON parsing) become incremental (`delete+insert` on `match_id`); facts and reports stay tables. Tested with real late data (re-fetching unparsed matches) and by proving an incremental build equals a full refresh |
| 11 | Automation with GitHub Actions |
| 12 | Documentation, README, dbt docs; a semantic layer (metrics defined once in dbt, from section 7) and an AI chatbot that answers questions by querying it; optional Snowflake target |

---

## 10. Decisions

| # | Decision | Status |
|---|---|---|
| D1 | History window | Patches 56-60 (7.37 to 7.41), i.e. since 2024-08-01 |
| D2 | Leagues | Revised 2026-11-17: premium and professional only, filtered before sampling with `/leagues` (restored). The earlier decision to drop `/leagues` rested on 100 recent matches, all professional; the loaded sample showed 1,260 of 3,628 in `excluded` leagues. Sample redrawn from eligible matches with the same seed |
| D3 | Minimum picks for hero win rate and performance | Decided 2026-12-03: 20 picks. Picks per hero per patch: median 51-66; under 20 picks: 6 / 22 / 18 / 21 / 29 heroes (5-23%); under 50 would flag 34-50%, too strict. Applies only to win rate and performance (calculated from the hero's own picks): they are shown with `is_reliable` = false below 20, and their patch-to-patch changes are NULL unless the hero has 20+ picks in both patches. Pick, ban and contest rates (calculated over every match in the patch) and their changes are never gated, so a hero falling out of the meta after a nerf stays visible. No rows are dropped. Stage 9 showed 20 is a low bar for performance changes: the most extreme GPM and KDA movers are mostly heroes with 20-30 games. The planned fix is a larger sample (D4) |
| D4 | Sample size per patch | 1,000 per patch (5,000 matches) to start; can be increased later. Planned (2026-12-06): increase the sample when time allows, mainly so Q3's per-hero performance changes rest on more games (the resumable loader spreads the extra API calls over several days). If the sample is expanded or redrawn (more matches or patches), add a `relationships` test from `stg_opendota__pro_matches.league_id` to `stg_opendota__leagues` (warn), since a match with an unknown league is silently excluded by the tier filter |
| D5 | Presentation layer | Revised 2026-12-03: a semantic layer plus an AI chatbot instead of a dashboard. Metrics (section 7) are defined once in dbt's semantic layer; a chatbot answers questions in plain English by querying those metrics rather than writing its own SQL, so every answer uses the same definitions. Tooling (MetricFlow with dbt Core and DuckDB, dbt's MCP server, or an LLM API with a custom tool) and where the API key lives (`.env`, not committed) to be confirmed at Stage 12. Options researched 2026-12-03, choose at Stage 12: (1) MetricFlow (open source, Apache 2.0) with dbt Core and DuckDB plus a custom AI connector: metrics defined in dbt, the most dbt-native; (2) Wren AI (open-source core, Apache 2.0): imports dbt models, descriptions and relationships locally, MCP server built in, the AI writes SQL guided by its own semantic layer (MDL); (3) anfra (open source, Apache 2.0, from the Holistics team): local, reads a DuckDB file, metrics defined in its own AMQL, Claude answers from governed metrics over MCP, includes dashboards, no dbt integration, newest. The Stage 9 table design (D11) suits all three |
| D6 | Where the database lives for scheduled runs | Decide at Stage 11 |
| D7 | Player SCD Type 2 dimension | Deferred: not needed by the chosen questions |
| D8 | New matches after the backfill | Deferred to Stage 11: decide whether new matches are added in full (flagged as not sampled) or sampled per patch. If new matches are tier-filtered, add the same league `relationships` test as in D4 |
| D9 | Game mode | Decided 2026-11-19: Captains Mode only (`game_mode = 2`) for every question, so all reports share one set of matches. Filtered in the facts (sampled and Captains Mode), not in staging. No top-up: 941-994 matches per patch. Facts test that Captains Mode matches have exactly 10 picks (error) and at most 14 bans |
| D10 | History of hero and item attributes | Deferred: dimensions are Type 1 (current names and costs). OpenDota's constants have no history; raw keeps every load from 2026-11-12, so a dbt snapshot could build Type 2 history from Stage 11 onwards if a question needs it (e.g. item cost per patch) |
| D11 | Stage 9 table design | Decided 2026-12-03: Stage 9 tables serve both the reports and the Stage 12 semantic layer (MetricFlow, open source, local with dbt Core and DuckDB). Each has a single-column key (surrogate where the grain is composite), a time dimension (`date_day`, or `patch_start_date` for patch-grain reports), the shared entity names (`match_id`, `patch_id`, `hero_id`, `item_id`) and counts and sums beside every rate. Two building blocks added: `fct_match_objective_summary` and `fct_player_match_items` |

---

## 11. Findings (Stage 9)

Over 4,857 Captains Mode matches in premium and professional leagues (941 to 994 per patch), patches 7.37 to 7.41.

### Q1: hero meta

| Patch | Most contested hero | Contest rate | Picked / banned |
|---|---|---|---|
| 7.37 | Dragon Knight | 54.9% | 21.1% / 33.8% |
| 7.38 | Tiny | 67.6% | 31.0% / 36.6% |
| 7.39 | Queen of Pain | 71.1% | 20.3% / 50.8% |
| 7.40 | Jakiro | 86.5% | 30.2% / 56.3% |
| 7.41 | Lone Druid | 69.3% | 10.7% / 58.6% |

- **The balance cycle is visible in the data.** Four of the ten biggest risers in contest rate are among the ten biggest fallers one patch later: Jakiro (+55 points in 7.40, then -79 in 7.41, from 300 picks to 49), Shadow Demon (+54, then -58), Tinker (+47 in 7.38, then -48) and Ancient Apparition (+56, then -43). The likely cause is a nerf after each hero dominated (not verified against patch notes).
- **"Ban it, don't play it":** Lone Druid in 7.41 was banned in 58.6% of matches but picked in only 10.7%, and won 66.0% of the 103 games it was let through. Tinker in 7.38 followed the same pattern (51.8% banned, 9.7% picked).
- **Lone Druid had no picks or bans in 7.40,** then became the most contested hero in 7.41; possibly unavailable in Captains Mode or reworked in 7.40 (to check).
- **Hoodwink in 7.41** is the most-picked hero in the data (41.1% pick rate), with a much lower ban rate (24.9%): teams let it through and play it.
- **Phantom Assassin** fell from 170 picks in 7.38 to 8 in 7.39.

### Q2: gameplay

| Patch | Avg length | Median length | Kills per minute | Radiant win rate | Roshan kills per match |
|---|---|---|---|---|---|
| 7.37 | 33.6 min | 31.8 min | 1.73 | 51.1% | 1.34 |
| 7.38 | 35.5 min | 33.5 min | 1.68 | 51.1% | 1.52 |
| 7.39 | 36.3 min | 34.4 min | 1.65 | 50.9% | 1.57 |
| 7.40 | 37.3 min | 36.5 min | 1.42 | 49.4% | 1.87 |
| 7.41 | 40.9 min | 39.6 min | 1.34 | 52.5% | 1.98 |

- **Games got longer in every patch:** +7.3 minutes on average (+22%) from 7.37 to 7.41; the median moved the same way, so it is not a few long games.
- **Kills per minute fell 23%,** while kills per game stayed roughly flat (about 58 to 55): the same amount of fighting spread over longer games.
- **Roshan kills rose** from 1.34 to 1.98 per match, and also per minute (about 0.040 to 0.048).
- **The early game didn't change:** first blood at about 1.3 to 1.5 minutes and the first tower at about 10 minutes in every patch.
- **Side balance stayed even:** 49.4% to 52.5% Radiant wins, within chance at about 1,000 matches per patch.
- **Tormentor kills are not comparable** across the window (0 in 7.37 and 7.38: most likely missing from the parsed data, section 4).

### Q3: hero performance

- **Reliable movers (100+ games):** Tiny +196 GPM in 7.41 (193 games), Snapfire +190 (7.41, 106), Necrophos +175 (7.41, 114), Windranger -161 (7.38, 198), Weaver -134 (7.38, 124).
- **Treat the most extreme movers with caution.** Many are heroes just above 20 games (Naga Siren +258 GPM on 27 games in 7.40), and several swing up in one patch and down in the next (Naga Siren and Lifestealer KDA in 7.40 then 7.41): consistent with small-sample noise and regression to the mean as much as with balance changes.
- **GPM depends on role:** a hero moved from support to core gains GPM without getting stronger, and the data has no player positions. Longer games (Q2) also raise GPM generally.
- Planned fix: a larger sample (D4).

### Q4: items

- **The top 10 by purchase rate barely changed:** Boots of Speed, Tango, Iron Branch, Magic Stick and Wand, Town Portal Scroll, wards and Clarity in every patch. Starting items are bought about 1.5 minutes before the horn (median -1.48 minutes).
- **Clarity rose steadily,** from 51.2% of players in 7.37 to 70.8% in 7.41; Town Portal Scrolls from 77.5% to 86.9%.
- **Biggest changes between patches:** Faerie Fire +20.2 points (7.41), Aghanim's Shard +13.7 (7.41), Ring of Health +12.5 (7.40), Ring of Regen +9.8 (7.40); Cloak -10.7 (7.41), Circlet -9.7 and Bracer -8.6 (7.38).
- **Sustain items gained** (Clarity, Ring of Health, Ring of Regen, Faerie Fire) alongside longer games: a plausible link, not a proven cause.
- Mid-game components (Staff of Wizardry, Ogre Axe) enter the top 10 from 7.38, bought around minute 20.

### Limitations
- One sample of about 1,000 Captains Mode matches per patch; per-hero performance changes near 20 games are noisy (D3, D4).
- No player positions, so GPM and KDA changes mix role changes with balance changes.
- Item costs are current, not per patch (D10).
- Tormentor kills are missing from early parsed data.
- Causes (nerfs, buffs, reworks) are inferred from the data, not checked against patch notes.
