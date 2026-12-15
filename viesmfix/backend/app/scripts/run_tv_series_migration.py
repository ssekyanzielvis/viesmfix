"""Run TV Series complete ecosystem migration against Supabase PostgreSQL."""
import asyncio
import os
import sys

# Ensure backend root is on sys.path
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..")))

from app.core.config import settings
import asyncpg


async def main():
    dsn = settings.DATABASE_URL
    print(f"Connecting to database...")
    # asyncpg handles full multi-statement scripts directly via connection.execute()
    conn = await asyncpg.connect(dsn, timeout=30.0)
    try:
        migration_file = os.path.abspath(
            os.path.join(os.path.dirname(__file__), "..", "..", "..", "supabase", "tv_series_complete_ecosystem_migration.sql")
        )
        print(f"Reading {migration_file}...")
        with open(migration_file, "r", encoding="utf-8") as f:
            sql = f.read()
        print("Executing migration script...")
        await conn.execute(sql)
        print("SUCCESS: TV Series migration applied cleanly to Supabase PostgreSQL!")
    finally:
        await conn.close()


if __name__ == "__main__":
    asyncio.run(main())
