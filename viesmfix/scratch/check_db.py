import asyncio
import asyncpg
import sys

async def main():
    print("Connecting...", flush=True)
    conn = await asyncio.wait_for(asyncpg.connect(
        'postgresql://postgres.fruetivdirwjotdnhlny:aWYnBb0PIDDlRzre@aws-0-eu-west-3.pooler.supabase.com:5432/postgres'
    ), timeout=10)
    print("Connected!", flush=True)
    
    tables = await conn.fetch("SELECT table_name FROM information_schema.tables WHERE table_schema='public' ORDER BY table_name")
    print(f"Total tables: {len(tables)}", flush=True)
    for t in tables:
        tname = t['table_name']
        try:
            count = await asyncio.wait_for(conn.fetchval(f'SELECT count(*) FROM "{tname}"'), timeout=2)
            print(f" - {tname}: {count} rows", flush=True)
        except Exception as e:
            print(f" - {tname}: error ({e})", flush=True)
    await conn.close()

if __name__ == '__main__':
    asyncio.run(main())
