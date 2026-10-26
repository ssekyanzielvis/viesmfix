import asyncio
import asyncpg

async def main():
    conn = await asyncpg.connect(
        'postgresql://postgres.fruetivdirwjotdnhlny:aWYnBb0PIDDlRzre@aws-0-eu-west-3.pooler.supabase.com:5432/postgres'
    )
    for table in ['movies', 'media_streams', 'live_streams', 'categories', 'profiles']:
        try:
            count = await conn.fetchval(f'SELECT count(*) FROM {table}')
            print(f"{table}: {count} rows")
            if count > 0:
                rows = await conn.fetch(f'SELECT * FROM {table} LIMIT 3')
                for r in rows:
                    print('   ', dict(r))
        except Exception as e:
            print(f"{table}: error -> {e}")
    await conn.close()

if __name__ == '__main__':
    asyncio.run(main())
