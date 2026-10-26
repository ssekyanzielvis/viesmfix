import asyncio
import asyncpg

DATABASE_URL = "postgresql://postgres.fruetivdirwjotdnhlny:aWYnBb0PIDDlRzre@aws-0-eu-west-3.pooler.supabase.com:5432/postgres"

async def main():
    conn = await asyncpg.connect(DATABASE_URL)
    
    rows = await conn.fetch("SELECT id, email, raw_user_meta_data, created_at FROM auth.users")
    print(f"Total Users in auth.users: {len(rows)}")
    for row in rows:
        print(f"ID: {row['id']}, Email: {row['email']}, Meta: {row['raw_user_meta_data']}")
        
    p_rows = await conn.fetch("SELECT id, username, email, full_name, role FROM profiles")
    print(f"\nTotal Users in public.profiles: {len(p_rows)}")
    for r in p_rows:
        print(f"ID: {r['id']}, Username: {r['username']}, FullName: {r['full_name']}, Email: {r['email']}, Role: {r['role']}")
        
    await conn.close()

if __name__ == "__main__":
    asyncio.run(main())
