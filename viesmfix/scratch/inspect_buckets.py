import asyncio
import asyncpg

async def main():
    conn = await asyncpg.connect(
        'postgresql://postgres.fruetivdirwjotdnhlny:aWYnBb0PIDDlRzre@aws-0-eu-west-3.pooler.supabase.com:5432/postgres'
    )
    buckets = await conn.fetch("SELECT id, name, public FROM storage.buckets")
    print("Buckets in storage.buckets:")
    for b in buckets:
        print(dict(b))

    # Also check if avatars bucket exists, if not create it
    if not any(b['id'] == 'avatars' for b in buckets):
        print("Creating 'avatars' public bucket...")
        await conn.execute("""
            INSERT INTO storage.buckets (id, name, public)
            VALUES ('avatars', 'avatars', true)
            ON CONFLICT (id) DO NOTHING;
        """)
        print("Created avatars bucket!")

    await conn.close()

if __name__ == '__main__':
    asyncio.run(main())
