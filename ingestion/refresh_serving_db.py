"""
Copy the tables Wren needs (SERVING_TABLES) into data/serving/dota_serving.duckdb, the read-only copy Wren queries.

The copy lives in its own folder because Wren opens every .duckdb file in the folder its profile points at:
pointing Wren at data/ would also open the pipeline's dota.duckdb.

Builds the copy in a temporary file outside that folder, then swaps it in, so Wren never sees a half-built
database. Run after dbt build (it's a step of run_daily.ps1).
"""

import sys

import duckdb

from warehouse import DATABASE_PATH

SERVING_DIR = DATABASE_PATH.parent / "serving"                  # data/serving/ holds only the serving copy
SERVING_PATH = SERVING_DIR / "dota_serving.duckdb"
TEMP_PATH = DATABASE_PATH.parent / "dota_serving.tmp.duckdb"    # built outside SERVING_DIR, so Wren never sees it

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


def build_copy():
    """Build the serving copy in TEMP_PATH from the pipeline database (opened read-only)."""
    TEMP_PATH.unlink(missing_ok=True)
    con = duckdb.connect(str(TEMP_PATH))
    try:
        con.execute(f"attach '{DATABASE_PATH.as_posix()}' as pipeline (read_only)")

        for schema, table in SERVING_TABLES:
            con.execute(f"create schema if not exists {schema}")
            con.execute(f"create table {schema}.{table} as select * from pipeline.{schema}.{table}")

        con.execute("detach pipeline")
    finally:
        con.close()


def swap_in():
    """Replace the live serving copy with the new one."""
    SERVING_DIR.mkdir(parents=True, exist_ok=True)
    try:
        TEMP_PATH.replace(SERVING_PATH)
    except PermissionError:
        # On Windows a file can't be replaced while another program has it open.
        TEMP_PATH.unlink(missing_ok=True)
        sys.exit(
            f"Couldn't replace {SERVING_PATH}: it's open in another program (Wren, Claude Code or DBeaver?). "
            "Close it and run this again; the previous copy is unchanged."
        )


def refresh_serving_db():
    build_copy()
    swap_in()
    size_mb = SERVING_PATH.stat().st_size / 1_000_000
    print(f"Copied {len(SERVING_TABLES)} tables into {SERVING_PATH} ({size_mb:.1f} MB)")


if __name__ == "__main__":
    refresh_serving_db()