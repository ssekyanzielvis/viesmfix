import asyncio
import asyncpg

DATABASE_URL = "postgresql://postgres:aWYnBb0PIDDlRzre@db.fruetivdirwjotdnhlny.supabase.co:5432/postgres"

async def main():
    conn = await asyncpg.connect(DATABASE_URL)
    
    rows = await conn.fetch("SELECT id, email, raw_user_meta_data FROM auth.users")
    print("Users in DB:")
    for row in rows:
        print(f"ID: {row['id']}, Email: {row['email']}, Meta: {row['raw_user_meta_data']}")
        
    await conn.close()

if __name__ == "__main__":
    asyncio.run(main())
