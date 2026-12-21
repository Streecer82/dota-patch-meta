"""
Create every raw table, empty, from ci/raw_schema.sql. Used by CI (and the local rehearsal).

Refuses to run against the real database: it's only for a fresh, empty file set with DUCKDB_PATH.
"""

from pathlib import Path

from warehouse import DATABASE_PATH, DEFAULT_DATABASE_PATH, RAW_SCHEMA, get_connection

SCHEMA_FILE = Path(__file__).resolve().parent.parent / "ci" / "raw_schema.sql"


def create_empty_raw_tables():
    if DATABASE_PATH.resolve() == DEFAULT_DATABASE_PATH.resolve():
        raise SystemExit("DUCKDB_PATH isn't set: refusing to run against the real database.")

    con = get_connection()
    try:
        con.execute(SCHEMA_FILE.read_text())
        tables = con.execute(
            "select table_name from duckdb_tables() where schema_name = ? order by table_name",
            [RAW_SCHEMA],
        ).fetchall()
    finally:
        con.close()

    print(f"Created {len(tables)} empty raw tables in {DATABASE_PATH}:")
    for (table_name,) in tables:
        print(f"  {table_name}")


if __name__ == "__main__":
    create_empty_raw_tables()