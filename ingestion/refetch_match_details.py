"""
Re-fetch details for sampled matches that weren't parsed the first time.
Saves each new response as a new raw row (raw stays append-only); the next
incremental dbt build replaces the old version.

Run from the project root, with the venv active and dbt not running:
    python ingestion/refetch_match_details.py
"""

from api import get_json
from warehouse import get_connection, create_raw_table, save_response

TABLE_NAME = "match_details"

UNPARSED_SQL = """
    select m.match_id
    from main_staging.stg_opendota__matches m
    join main_staging.stg_opendota__match_sample s using (match_id)
    where not m.is_parsed
    order by m.match_id
"""


def refetch_unparsed():
    con = get_connection()
    create_raw_table(con, TABLE_NAME)

    match_ids = [row[0] for row in con.execute(UNPARSED_SQL).fetchall()]
    print(f"{len(match_ids)} unparsed sampled matches to re-fetch")

    now_parsed = 0
    for match_id in match_ids:
        endpoint = f"/matches/{match_id}"
        try:
            data = get_json(endpoint)
        except requests.HTTPError as error:
            print(f"  {match_id}: request failed ({error}); skipped")
            continue

        save_response(con, TABLE_NAME, endpoint, None, data)

        if data.get("objectives"):
            now_parsed += 1
            print(f"  {match_id}: parsed now ({len(data['objectives'])} objective events)")
        else:
            print(f"  {match_id}: still not parsed")

    print(f"Done: {now_parsed} of {len(match_ids)} re-fetched matches are now parsed")
    con.close()


if __name__ == "__main__":
    refetch_unparsed()