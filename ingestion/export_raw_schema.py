"""
Write the CREATE TABLE statements for every raw table to ci/raw_schema.sql.

CI runs that file to create the raw tables empty, so dbt's sources exist without any data.
Re-run this whenever a raw table's columns change.
"""

from pathlib import Path

import duckdb

from warehouse import DEFAULT_DATABASE_PATH, RAW_SCHEMA

SCHEMA_FILE = Path(__file__).resolve().parent.parent / "ci" / "raw_schema.sql"


def export_raw_schema():
    con = duckdb.connect(str(DEFAULT_DATABASE_PATH), read_only=True)
    try:
        rows = con.execute(
            "select table_name, sql from duckdb_tables() where schema_name = ? order by table_name",
            [RAW_SCHEMA],
        ).fetchall()
    finally:
        con.close()

    statements = [f"create schema if not exists {RAW_SCHEMA};"]
    for table_name, sql in rows:
        statements.append(sql.strip().rstrip(";") + ";")
        print(f"  {table_name}")

    SCHEMA_FILE.parent.mkdir(parents=True, exist_ok=True)
    SCHEMA_FILE.write_text("\n\n".join(statements) + "\n")
    print(f"Wrote {len(rows)} table definitions to {SCHEMA_FILE}")


if __name__ == "__main__":
    export_raw_schema()