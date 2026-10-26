import asyncio
import asyncpg

async def main():
    conn = await asyncpg.connect(
        'postgresql://postgres.fruetivdirwjotdnhlny:aWYnBb0PIDDlRzre@aws-0-eu-west-3.pooler.supabase.com:5432/postgres'
    )
    for table in ['watch_history', 'analytics_events', 'user_subscriptions', 'storage.buckets']:
        try:
            cols = await conn.fetch(f"""
                SELECT column_name, data_type 
                FROM information_schema.columns 
                WHERE table_name = '{table.split('.')[-1]}'
                ORDER BY ordinal_position
            """)
            print(f"TABLE {table}:")
            for c in cols:
                print(f"  - {c['column_name']} ({c['data_type']})")
        except Exception as e:
            print(f"TABLE {table} error: {e}")

    await conn.close()

if __name__ == '__main__':
    asyncio.run(main())
