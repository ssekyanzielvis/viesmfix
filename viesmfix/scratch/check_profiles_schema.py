import asyncio
import asyncpg

DATABASE_URL = 'postgresql://postgres.fruetivdirwjotdnhlny:aWYnBb0PIDDlRzre@aws-0-eu-west-3.pooler.supabase.com:5432/postgres'

async def main():
    conn = await asyncpg.connect(DATABASE_URL)
    rows = await conn.fetch("SELECT tablename, rowsecurity FROM pg_tables WHERE schemaname = 'public' AND tablename = 'profiles';")
    print("Row security for profiles:", [dict(r) for r in rows])
    
    policies = await conn.fetch("SELECT policyname, permissive, roles, cmd, qual, with_check FROM pg_policies WHERE schemaname = 'public' AND tablename = 'profiles';")
    print("Policies on profiles:")
    for p in policies:
        print(" ", dict(p))
    await conn.close()

if __name__ == "__main__":
    asyncio.run(main())
