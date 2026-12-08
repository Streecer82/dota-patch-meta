"""
Top up the pro match list with matches played since the last completed run.

/proMatches only pages backwards, so: fetch the newest page, then page back
until reaching the checkpoint (the newest match ID of the last COMPLETED run).
The checkpoint is only written after a run finishes, so a run that stops
part-way can't leave a gap: the next run simply pages back further.

Run from the project root, with the venv active:
    python ingestion/load_new_matches.py
"""

from api import get_json, RateLimitError
from warehouse import get_connection, create_raw_table, save_response, RAW_SCHEMA

TABLE_NAME = "pro_matches"
ENDPOINT = "/proMatches"
CHECKPOINT_TABLE = "match_list_checkpoints"
MAX_PAGES = 100   # safety stop; about 10,000 matches
LOOKBACK_SECONDS = 3 * 24 * 60 * 60 

NEWEST_LISTED_SQL = f"""
    select max((match ->> 'match_id')::bigint)
    from (select unnest(response::json[]) as match from {RAW_SCHEMA}.{TABLE_NAME})
"""


def get_checkpoint(con):
    """Newest match ID known to be complete. First run: the backfill's newest match."""
    con.execute(f"""
        create table if not exists {RAW_SCHEMA}.{CHECKPOINT_TABLE} (
            completed_at timestamp,
            newest_match_id bigint
        )
    """)
    checkpoint = con.execute(
        f"select max(newest_match_id) from {RAW_SCHEMA}.{CHECKPOINT_TABLE}"
    ).fetchone()[0]
    if checkpoint is None:
        checkpoint = con.execute(NEWEST_LISTED_SQL).fetchone()[0]
    return checkpoint


def save_checkpoint(con, newest_match_id):
    con.execute(
        f"insert into {RAW_SCHEMA}.{CHECKPOINT_TABLE} values (current_timestamp at time zone 'UTC', ?)",
        [newest_match_id],
    )

def get_start_time(con, match_id):
    """Start time (Unix seconds) of a listed match."""
    return con.execute(f"""
        select max((match ->> 'start_time')::bigint)
        from (select unnest(response::json[]) as match from {RAW_SCHEMA}.{TABLE_NAME})
        where (match ->> 'match_id')::bigint = ?
    """, [match_id]).fetchone()[0]


def load_new_matches(max_pages=MAX_PAGES):
    con = get_connection()
    create_raw_table(con, TABLE_NAME)
    checkpoint = get_checkpoint(con)
    stop_before = get_start_time(con, checkpoint) - LOOKBACK_SECONDS
    print(f"Checkpoint: matches up to {checkpoint} are complete; "
              f"paging back to 3 days before it")

    params = None
    newest_seen = None
    new_match_ids = set()
    reached_checkpoint = False
    
    for page_number in range(1, max_pages + 1):
        page = get_json(ENDPOINT, params)
        if not page:
            print("Empty page; stopping")
            break

        save_response(con, TABLE_NAME, ENDPOINT, params, page)

        page_ids = [match["match_id"] for match in page]
        if newest_seen is None:
            newest_seen = max(page_ids)
        new_match_ids.update(i for i in page_ids if i > checkpoint)
        oldest_on_page = min(page_ids)
        oldest_start = min(match["start_time"] for match in page)
        print(f"Page {page_number}: {len(page)} matches, oldest {oldest_on_page}")

        if oldest_start < stop_before:
            reached_checkpoint = True
            break
        params = {"less_than_match_id": oldest_on_page}

    if reached_checkpoint:
        save_checkpoint(con, newest_seen)
        print(f"Done: {len(new_match_ids)} new matches; checkpoint moved to {newest_seen}")
    else:
        print(f"stopped before reaching the lookback window ({len(new_match_ids)} new so far); "
              f"checkpoint unchanged, so the next run continues")

    con.close()


if __name__ == "__main__":
    try:
        load_new_matches()
    except RateLimitError:
        print("Hit OpenDota's rate limit; skipping reference data today.")