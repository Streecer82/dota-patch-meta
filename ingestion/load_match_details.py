"""
Fetch the full detail for every eligible match into raw_opendota.match_details
(decisions D4 and D8): listed pro matches since 2024-08-01 (patch 7.37 onwards)
in premium or professional leagues. Captains Mode is only known once the details
are fetched, so that filter happens later, in dbt.

Newest first, so each day's new matches are fetched before the historical
backlog continues. Resumable: each run only fetches matches with no detail
saved yet and no recorded failure. A failure for one match (e.g. 404) is
recorded and skipped; if the API keeps refusing (rate limit), the run stops
and can simply be run again later.

Reads two dbt staging views (stg_opendota__pro_matches, stg_opendota__leagues),
so dbt must have been built at least once. They are views, so they always
reflect the latest raw data without a dbt build in between.

Run from the project root, with the venv active:
    python ingestion/load_match_details.py
"""

import requests

from api import get_json, RateLimitError, ServerError
from warehouse import get_connection, create_raw_table, save_response, RAW_SCHEMA

TABLE_NAME = "match_details"
FAILURES_TABLE = "match_detail_failures"
MAX_MATCHES_PER_RUN = 2500   # stays within the daily API allowance
PROGRESS_EVERY = 50
MAX_SERVER_ERRORS_IN_A_ROW = 3

QUEUE_SQL = f"""
    with matches as (

        select match_id, league_id, started_at_utc
        from main_staging.stg_opendota__pro_matches
        where started_at_utc >= timestamp '2024-08-01'

    ),

    leagues as (

        select league_id
        from main_staging.stg_opendota__leagues
        where league_tier in ('premium', 'professional')

    ),

    eligible_matches as (

        select m.match_id
        from matches m
        inner join leagues l on m.league_id = l.league_id

    )

    select e.match_id
    from eligible_matches e
    where not exists (
        select 1
        from {RAW_SCHEMA}.{TABLE_NAME} md
        where (md.response ->> 'match_id')::bigint = e.match_id
    )
    and not exists (
        select 1
        from {RAW_SCHEMA}.{FAILURES_TABLE} mdf
        where mdf.match_id = e.match_id
    )
    order by e.match_id desc
"""


def create_failures_table(con):
    """One row per match whose detail couldn't be fetched (not rate limits)."""
    con.execute(f"""
        create table if not exists {RAW_SCHEMA}.{FAILURES_TABLE} (
            failed_at  timestamp,
            match_id   bigint,
            error      varchar
        )
    """)


def find_queue(con):
    """Eligible match IDs with no detail saved and no recorded failure, newest first."""
    rows = con.execute(QUEUE_SQL).fetchall()
    return [row[0] for row in rows]


def record_failure(con, match_id, error):
    con.execute(
        f"insert into {RAW_SCHEMA}.{FAILURES_TABLE} values "
        f"(current_timestamp at time zone 'UTC', ?, ?)",
        [match_id, str(error)],
    )


def load_match_details(max_matches=MAX_MATCHES_PER_RUN):
    """Fetch details for queued matches, newest first, up to max_matches per run."""
    con = get_connection()
    create_raw_table(con, TABLE_NAME)
    create_failures_table(con)

    queue = find_queue(con)
    backlog = len(queue)
    print(f"{backlog} eligible matches still need details.")

    to_fetch = queue[:max_matches] if max_matches is not None else queue
    print(f"This run fetches up to {len(to_fetch)}.")

    saved = 0
    failed = 0
    server_errors_in_a_row = 0
    try:
        for number, match_id in enumerate(to_fetch, start=1):
            path = f"/matches/{match_id}"
            try:
                data = get_json(path)
            except RateLimitError:
                # OpenDota's limit, not this match's fault: stop for today, record nothing.
                print("Hit OpenDota's rate limit; stopping. The next run continues from the queue.")
                break
            except ServerError as error:
                 # One bad match, or OpenDota is down? Several in a row means down.
                server_errors_in_a_row += 1
                if server_errors_in_a_row >= MAX_SERVER_ERRORS_IN_A_ROW:
                    print("Several server errors in a row; OpenDota looks down. Stopping.")
                    break
                print(f"  Match {match_id} failed: {error}")
                continue
            except requests.HTTPError as error:
                # A problem with this one match (e.g. 404): record it and move on.
                record_failure(con, match_id, error)
                failed += 1
                print(f"  Match {match_id} failed: {error}")
                continue

            save_response(con, TABLE_NAME, path, None, data)
            saved += 1
            server_errors_in_a_row = 0

            if number % PROGRESS_EVERY == 0:
                print(f"Progress: {number} of {len(to_fetch)} done ({failed} failed)")
    finally:
        # Runs however the loop ends: finished, rate-limited, or crashed.
        print(f"Finished: {saved} saved, {failed} failed; "
              f"about {backlog - saved - failed} still to fetch.")
        con.close()


if __name__ == "__main__":
    load_match_details()