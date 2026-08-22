import asyncio
import os
from sqlalchemy.ext.asyncio import create_async_engine
from sqlalchemy import text

DATABASE_URL = os.getenv("DATABASE_URL", "postgresql+asyncpg://postgres:postgres@localhost:5432/postgres")
engine = create_async_engine(DATABASE_URL, echo=True)

schema_sql = """
-- Create the Enum Type for Status
DO $$ 
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'content_status') THEN
        CREATE TYPE content_status AS ENUM ('DRAFT', 'PENDING_REVIEW', 'APPROVED', 'SCHEDULED', 'PUBLISHED', 'ARCHIVED', 'DELETED');
    END IF;
END $$;

-- Alter Movies Table
ALTER TABLE movies ADD COLUMN IF NOT EXISTS status content_status DEFAULT 'DRAFT';
UPDATE movies SET status = 'PUBLISHED' WHERE is_published = true;
ALTER TABLE movies DROP COLUMN IF EXISTS is_published;

-- Alter TV Series Table
ALTER TABLE tv_series ADD COLUMN IF NOT EXISTS status content_status DEFAULT 'DRAFT';
UPDATE tv_series SET status = 'PUBLISHED' WHERE is_published = true;
ALTER TABLE tv_series DROP COLUMN IF EXISTS is_published;

-- Alter Episodes Table
ALTER TABLE episodes ADD COLUMN IF NOT EXISTS status content_status DEFAULT 'DRAFT';
UPDATE episodes SET status = 'PUBLISHED' WHERE is_published = true;
ALTER TABLE episodes DROP COLUMN IF EXISTS is_published;
"""

async def run_migration():
    async with engine.begin() as conn:
        await conn.execute(text(schema_sql))
    print("Phase 4 Migration completed successfully!")

if __name__ == "__main__":
    asyncio.run(run_migration())
