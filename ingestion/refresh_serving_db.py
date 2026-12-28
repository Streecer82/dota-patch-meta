"""
Copy the marts and reports into data/dota_serving.duckdb, the read-only copy Wren queries.

Builds the copy in a temporary file, then swaps it in, so Wren never sees a half-built database.
Run after dbt build (it's the last step of run_daily.ps1).
"""

import duckdb

from warehouse import DATABASE_PATH

SERVING_PATH = DATABASE_PATH.parent / "dota_serving.duckdb"
TEMP_PATH = DATABASE_PATH.parent / "dota_serving.tmp.duckdb"
# The tables Wren can see: reports, dimensions and match-level facts.
# Item-level facts (purchases, player-match items, final items) are left out: they're
# about 28 million rows, and rpt_item_patch_popularity already covers the item questions.
SERVING_TABLES = [
    ("main_marts", "dim_date"),
    ("main_marts", "dim_heroes"),
    ("main_marts", "dim_items"),
    ("main_marts", "dim_patches"),
    ("main_marts", "fct_matches"),
    ("main_marts", "fct_match_objective_summary"),
    ("main_marts", "fct_picks_bans"),
    ("main_marts", "fct_player_match_stats"),
    ("main_reports", "rpt_hero_patch_meta"),
    ("main_reports", "rpt_hero_patch_performance"),
    ("main_reports", "rpt_item_patch_popularity"),
    ("main_reports", "rpt_patch_gameplay"),
]


def refresh_serving_db():
    TEMP_PATH.unlink(missing_ok=True)
    con = duckdb.connect(str(TEMP_PATH))
    try:
        # Open the real database read-only, under the name "pipeline".
        con.execute(f"attach '{DATABASE_PATH.as_posix()}' as pipeline (read_only)")

        for schema, table in SERVING_TABLES:
            con.execute(f"create schema if not exists {schema}")
            con.execute(f"create table {schema}.{table} as select * from pipeline.{schema}.{table}")

        con.execute("detach pipeline")
    finally:
        con.close()

    TEMP_PATH.replace(SERVING_PATH)  # swap the finished copy in
    print(f"Copied {len(SERVING_TABLES)} tables into {SERVING_PATH}")


if __name__ == "__main__":
    refresh_serving_db()