-- ViesMFix Cloudflare Stream integration
-- Run after schema.sql and enterprise_schema.sql.
-- This migration is additive and preserves existing movie/media_streams records.

ALTER TABLE movies
  ADD COLUMN IF NOT EXISTS tmdb_id INTEGER,
  ADD COLUMN IF NOT EXISTS publication_status TEXT NOT NULL DEFAULT 'Draft',
  ADD COLUMN IF NOT EXISTS is_published BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS video_availability TEXT NOT NULL DEFAULT 'unavailable';

UPDATE movies
SET tmdb_id = id
WHERE tmdb_id IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_movies_tmdb_id ON movies(tmdb_id);
CREATE INDEX IF NOT EXISTS idx_movies_publication ON movies(is_published, publication_status);

CREATE TABLE IF NOT EXISTS video_assets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  movie_id INTEGER NOT NULL REFERENCES movies(id) ON DELETE CASCADE,
  cloudflare_uid TEXT UNIQUE,
  upload_session_id UUID,
  status TEXT NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft', 'uploading', 'processing', 'ready', 'failed', 'archived')),
  duration_seconds INTEGER,
  size_bytes BIGINT,
  content_type TEXT,
  error_message TEXT,
  processed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_video_assets_movie ON video_assets(movie_id);
CREATE INDEX IF NOT EXISTS idx_video_assets_status ON video_assets(status);

CREATE TABLE IF NOT EXISTS upload_sessions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  movie_id INTEGER NOT NULL REFERENCES movies(id) ON DELETE CASCADE,
  video_asset_id UUID REFERENCES video_assets(id) ON DELETE SET NULL,
  cloudflare_uid TEXT,
  upload_url TEXT,
  filename TEXT NOT NULL,
  content_type TEXT,
  size_bytes BIGINT,
  status TEXT NOT NULL DEFAULT 'created'
    CHECK (status IN ('created', 'uploading', 'processing', 'completed', 'failed', 'cancelled')),
  error_message TEXT,
  created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_upload_sessions_movie ON upload_sessions(movie_id);
CREATE INDEX IF NOT EXISTS idx_upload_sessions_status ON upload_sessions(status);

ALTER TABLE video_assets
  DROP CONSTRAINT IF EXISTS video_assets_upload_session_fk;
ALTER TABLE video_assets
  ADD CONSTRAINT video_assets_upload_session_fk
  FOREIGN KEY (upload_session_id) REFERENCES upload_sessions(id) ON DELETE SET NULL;

CREATE TABLE IF NOT EXISTS content_rights (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  movie_id INTEGER NOT NULL REFERENCES movies(id) ON DELETE CASCADE,
  allowed_regions TEXT[] NOT NULL DEFAULT '{}',
  blocked_regions TEXT[] NOT NULL DEFAULT '{}',
  license_starts_at TIMESTAMPTZ,
  license_ends_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(movie_id)
);

CREATE TABLE IF NOT EXISTS cloudflare_webhook_events (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  event_id TEXT NOT NULL UNIQUE,
  cloudflare_uid TEXT,
  event_type TEXT NOT NULL,
  payload JSONB NOT NULL,
  received_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_cf_webhooks_uid ON cloudflare_webhook_events(cloudflare_uid);

ALTER TABLE video_assets ENABLE ROW LEVEL SECURITY;
ALTER TABLE upload_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE content_rights ENABLE ROW LEVEL SECURITY;
ALTER TABLE cloudflare_webhook_events ENABLE ROW LEVEL SECURITY;

-- These tables are accessed by FastAPI using the Supabase service role.
-- No direct public/client policies are intentionally created.

COMMENT ON TABLE video_assets IS 'Cloudflare Stream assets and processing state for platform movies';
COMMENT ON TABLE upload_sessions IS 'Server-created direct-upload sessions; clients never receive Cloudflare API credentials';
COMMENT ON TABLE cloudflare_webhook_events IS 'Idempotency ledger for Cloudflare Stream webhook deliveries';
