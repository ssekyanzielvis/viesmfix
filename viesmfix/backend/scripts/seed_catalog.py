import asyncio
import json
import os
import asyncpg
from dotenv import load_dotenv

# Load env variables from backend/.env
env_path = os.path.join(os.path.dirname(__file__), "../.env")
load_dotenv(env_path)

DATABASE_URL = os.getenv("DATABASE_URL", "")
# Convert to asyncpg connection string if necessary
pg_url = DATABASE_URL.replace("postgresql+asyncpg://", "postgresql://")

MOVIES_DATA = [
    {
        "id": 27205,
        "title": "Inception",
        "slug": "inception-2010",
        "overview": "Cobb, a skilled thief who commits corporate espionage by infiltrating the subconscious of his targets is offered a chance to regain his old life as payment for a task considered to be impossible: \"inception\", the implantation of another person's idea into a target's subconscious.",
        "poster_path": "/oYuLEt3zVCKq57qu2F8dT7NIa6f.jpg",
        "backdrop_path": "/s3TBrRGB1iav7gFOCNx3H31MoES.jpg",
        "release_date": "2010-07-15",
        "language": "en",
        "country": "US",
        "vote_average": 8.4,
        "vote_count": 35000,
        "popularity": 128.5,
        "genres": [{"id": 28, "name": "Action"}, {"id": 878, "name": "Science Fiction"}, {"id": 12, "name": "Adventure"}],
        "runtime": 148,
        "stream_url": "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8"
    },
    {
        "id": 157336,
        "title": "Interstellar",
        "slug": "interstellar-2014",
        "overview": "The adventures of a group of explorers who make use of a newly discovered wormhole to surpass the limitations on human space travel and conquer the vast distances involved in an interstellar voyage.",
        "poster_path": "/gEU2QniE6E77NI6lCU6MxlNBvIx.jpg",
        "backdrop_path": "/xJHokMbljvjADYdit5fK5VQsXEG.jpg",
        "release_date": "2014-11-05",
        "language": "en",
        "country": "US",
        "vote_average": 8.4,
        "vote_count": 34000,
        "popularity": 142.3,
        "genres": [{"id": 12, "name": "Adventure"}, {"id": 18, "name": "Drama"}, {"id": 878, "name": "Science Fiction"}],
        "runtime": 169,
        "stream_url": "https://demo.unified-streaming.com/k8s/features/stable/video/tears-of-steel/tears-of-steel.ism/.m3u8"
    },
    {
        "id": 155,
        "title": "The Dark Knight",
        "slug": "the-dark-knight-2008",
        "overview": "Batman raises the stakes in his war on crime. With the help of Lt. Jim Gordon and District Attorney Harvey Dent, Batman sets out to dismantle the remaining criminal organizations that plague the streets.",
        "poster_path": "/qJ2tW6WMUDux911r6m7haRef0WH.jpg",
        "backdrop_path": "/nMKdUUepR0i5zn0y1T4CsSB5chy.jpg",
        "release_date": "2008-07-16",
        "language": "en",
        "country": "US",
        "vote_average": 8.5,
        "vote_count": 31000,
        "popularity": 115.8,
        "genres": [{"id": 18, "name": "Drama"}, {"id": 28, "name": "Action"}, {"id": 80, "name": "Crime"}, {"id": 53, "name": "Thriller"}],
        "runtime": 152,
        "stream_url": "https://bitdash-a.akamaihd.net/content/sintel/hls/playlist.m3u8"
    },
    {
        "id": 693134,
        "title": "Dune: Part Two",
        "slug": "dune-part-two-2024",
        "overview": "Follow the mythic journey of Paul Atreides as he unites with Chani and the Fremen while on a path of revenge against the conspirators who destroyed his family.",
        "poster_path": "/1pdfLvkbY9ohJlCjQH2CZjjYVvJ.jpg",
        "backdrop_path": "/xOMo8BRK7PfcJv9JCnx7s5200SV.jpg",
        "release_date": "2024-02-27",
        "language": "en",
        "country": "US",
        "vote_average": 8.2,
        "vote_count": 5200,
        "popularity": 185.4,
        "genres": [{"id": 878, "name": "Science Fiction"}, {"id": 12, "name": "Adventure"}],
        "runtime": 166,
        "stream_url": "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8"
    },
    {
        "id": 76600,
        "title": "Avatar: The Way of Water",
        "slug": "avatar-the-way-of-water-2022",
        "overview": "Set more than a decade after the events of the first film, learn the story of the Sully family (Jake, Neytiri, and their kids), the trouble that follows them, the lengths they go to keep each other safe, the battles they fight to stay alive, and the tragedies they endure.",
        "poster_path": "/t6HIqrRAclMCA60NsSmeqe9RmNV.jpg",
        "backdrop_path": "/8YFL5QQVPy3AgrEQxNYVSgiPEbe.jpg",
        "release_date": "2022-12-14",
        "language": "en",
        "country": "US",
        "vote_average": 7.6,
        "vote_count": 11000,
        "popularity": 98.7,
        "genres": [{"id": 878, "name": "Science Fiction"}, {"id": 12, "name": "Adventure"}, {"id": 28, "name": "Action"}],
        "runtime": 192,
        "stream_url": "https://demo.unified-streaming.com/k8s/features/stable/video/tears-of-steel/tears-of-steel.ism/.m3u8"
    },
    {
        "id": 872585,
        "title": "Oppenheimer",
        "slug": "oppenheimer-2023",
        "overview": "The story of J. Robert Oppenheimer's role in the development of the atomic bomb during World War II.",
        "poster_path": "/8Gxv8gSFCU0XGDykEGv7zR1n2ua.jpg",
        "backdrop_path": "/rLb2cw69Pazuxaj0sRXQnnALVY9.jpg",
        "release_date": "2023-07-19",
        "language": "en",
        "country": "US",
        "vote_average": 8.1,
        "vote_count": 8900,
        "popularity": 112.1,
        "genres": [{"id": 18, "name": "Drama"}, {"id": 36, "name": "History"}],
        "runtime": 181,
        "stream_url": "https://bitdash-a.akamaihd.net/content/sintel/hls/playlist.m3u8"
    },
    {
        "id": 569094,
        "title": "Spider-Man: Across the Spider-Verse",
        "slug": "spider-man-across-the-spider-verse-2023",
        "overview": "After reuniting with Gwen Stacy, Brooklyn's full-time, friendly neighborhood Spider-Man is catapulted across the Multiverse, where he encounters the Spider-Society, a team of Spider-People charged with protecting the Multiverse's very existence.",
        "poster_path": "/8Vt6mWEReuy4Of61Lnj5Xj704m8.jpg",
        "backdrop_path": "/4HodYYKEIsGOdinkGi2Ucz6X9i0.jpg",
        "release_date": "2023-05-31",
        "language": "en",
        "country": "US",
        "vote_average": 8.4,
        "vote_count": 6400,
        "popularity": 134.7,
        "genres": [{"id": 16, "name": "Animation"}, {"id": 28, "name": "Action"}, {"id": 12, "name": "Adventure"}],
        "runtime": 140,
        "stream_url": "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8"
    }
]

async def seed():
    conn = None
    for attempt in range(1, 10):
        try:
            print(f"Connecting to database: {pg_url.split('@')[-1]} (attempt {attempt})...")
            conn = await asyncpg.connect(pg_url)
            print("Database connected!")
            break
        except Exception as e:
            print(f"Attempt {attempt} failed: {e}. Retrying in 2 seconds...")
            await asyncio.sleep(2)
    if not conn:
        print("Failed to connect after multiple attempts.")
        return

    movie_insert_sql = """
        INSERT INTO movies (
            id, title, slug, overview, poster_path, backdrop_path,
            release_date, language, country, vote_average, vote_count,
            popularity, genres, runtime, is_featured, is_published,
            cached_at, created_at, updated_at
        ) VALUES (
            $1, $2, $3, $4, $5, $6,
            $7::date, $8, $9, $10, $11,
            $12, $13::jsonb, $14, true, true,
            NOW(), NOW(), NOW()
        )
        ON CONFLICT (id) DO UPDATE SET
            title = EXCLUDED.title,
            slug = EXCLUDED.slug,
            overview = EXCLUDED.overview,
            poster_path = EXCLUDED.poster_path,
            backdrop_path = EXCLUDED.backdrop_path,
            release_date = EXCLUDED.release_date,
            vote_average = EXCLUDED.vote_average,
            popularity = EXCLUDED.popularity,
            genres = EXCLUDED.genres,
            runtime = EXCLUDED.runtime,
            is_published = true,
            updated_at = NOW();
    """

    stream_insert_sql = """
        INSERT INTO media_streams (
            movie_id, stream_url, quality_levels, is_premium, watermark_enabled, status, created_at, updated_at
        ) VALUES (
            $1, $2, $3::jsonb, false, false, 'active', NOW(), NOW()
        )
        ON CONFLICT (id) DO NOTHING;
    """

    from datetime import datetime
    for m in MOVIES_DATA:
        print(f"Seeding movie: {m['title']} (ID: {m['id']})...")
        rel_date = datetime.strptime(m["release_date"], "%Y-%m-%d").date()
        await conn.execute(
            movie_insert_sql,
            m["id"],
            m["title"],
            m["slug"],
            m["overview"],
            m["poster_path"],
            m["backdrop_path"],
            rel_date,
            m["language"],
            m["country"],
            float(m["vote_average"]),
            int(m["vote_count"]),
            float(m["popularity"]),
            json.dumps(m["genres"]),
            int(m["runtime"])
        )

        # Check if media_stream already exists for this movie
        existing = await conn.fetchval("SELECT id FROM media_streams WHERE movie_id = $1", m["id"])
        if existing:
            await conn.execute(
                "UPDATE media_streams SET stream_url = $1, status = 'active' WHERE movie_id = $2",
                m["stream_url"], m["id"]
            )
            print(f"  -> Stream updated for movie ID {m['id']}")
        else:
            await conn.execute(
                """
                INSERT INTO media_streams (movie_id, stream_url, is_premium, watermark_enabled, status, created_at, updated_at)
                VALUES ($1, $2, false, false, 'active', NOW(), NOW())
                """,
                m["id"], m["stream_url"]
            )
            print(f"  -> Stream created for movie ID {m['id']}")

    movie_count = await conn.fetchval("SELECT count(*) FROM movies")
    stream_count = await conn.fetchval("SELECT count(*) FROM media_streams")
    print(f"\nSeeding COMPLETE! Total Movies: {movie_count}, Total Streams: {stream_count}")
    await conn.close()

if __name__ == "__main__":
    asyncio.run(seed())
