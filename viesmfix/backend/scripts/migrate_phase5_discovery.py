import asyncio
import os
from dotenv import load_dotenv
load_dotenv()
from sqlalchemy.ext.asyncio import create_async_engine
from sqlalchemy import text

db_url = os.getenv("DATABASE_URL", "postgresql+asyncpg://postgres:postgres@localhost:5432/postgres")
if db_url.startswith("postgresql://"):
    db_url = db_url.replace("postgresql://", "postgresql+asyncpg://", 1)
DATABASE_URL = db_url
engine = create_async_engine(DATABASE_URL, echo=True)

schema_sql = """
-- Categories Table (For Dynamic & Static Categories)
CREATE TABLE IF NOT EXISTS categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  slug TEXT UNIQUE NOT NULL,
  description TEXT,
  type TEXT DEFAULT 'static', -- 'static' or 'dynamic'
  criteria JSONB DEFAULT '{}'::jsonb, -- dynamic filtering criteria
  sort_order INTEGER DEFAULT 0,
  is_active BOOLEAN DEFAULT true,
  is_featured BOOLEAN DEFAULT false,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);

-- Content Categories Mapping (Junction Table)
CREATE TABLE IF NOT EXISTS content_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  category_id UUID REFERENCES categories(id) ON DELETE CASCADE,
  content_type TEXT NOT NULL, -- 'movie', 'tv_series', 'episode', 'live'
  content_id TEXT NOT NULL,   -- The ID of the content (can be int or UUID, so storing as TEXT)
  added_at TIMESTAMPTZ DEFAULT now(),
  UNIQUE(category_id, content_type, content_id)
);

-- Content Tags Table (AI Generated or Manual)
CREATE TABLE IF NOT EXISTS content_tags (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL UNIQUE,
  slug TEXT UNIQUE NOT NULL,
  tag_type TEXT DEFAULT 'keyword', -- 'genre', 'ai_tag', 'keyword'
  created_at TIMESTAMPTZ DEFAULT now()
);

-- Content Tag Mapping (Junction Table)
CREATE TABLE IF NOT EXISTS content_tag_map (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tag_id UUID REFERENCES content_tags(id) ON DELETE CASCADE,
  content_type TEXT NOT NULL,
  content_id TEXT NOT NULL,
  confidence FLOAT DEFAULT 1.0, -- AI confidence score
  added_at TIMESTAMPTZ DEFAULT now(),
  UNIQUE(tag_id, content_type, content_id)
);

-- Ensure extended_metadata column exists on movies and tv_series
ALTER TABLE movies ADD COLUMN IF NOT EXISTS extended_metadata JSONB DEFAULT '{}'::jsonb;
ALTER TABLE tv_series ADD COLUMN IF NOT EXISTS extended_metadata JSONB DEFAULT '{}'::jsonb;
"""

async def run_migration():
    async with engine.begin() as conn:
        await conn.execute(text(schema_sql))
    print("Phase 5 Migration completed successfully!")

if __name__ == "__main__":
    asyncio.run(run_migration())
