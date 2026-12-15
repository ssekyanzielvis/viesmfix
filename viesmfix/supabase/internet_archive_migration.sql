-- ============================================================================
-- ViesMFix: Internet Archive Hybrid Streaming & Rights Verification Migration
-- Target Environment: Supabase PostgreSQL 14+
-- ============================================================================
-- Non-destructive, additive migration:
--  1. Creates `movie_streaming_sources` to support hybrid multi-source playback
--     (Cloudflare Stream, Internet Archive MP4, and Direct/Local Streams)
--     with administrator-controlled preferred source selection.
--  2. Creates `internet_archive_imports` to store Internet Archive identifiers,
--     video file metadata, TMDB match confidence, and mandatory copyright/license
--     verification fields (defaulting to 'pending_verification').
--  3. Preserves all existing tables, movie records, Cloudflare Stream assets,
--     and Row-Level Security (RLS) policies.
-- ============================================================================

-- ── 1. Multi-Source Playback Registry (`movie_streaming_sources`) ────────────
CREATE TABLE IF NOT EXISTS movie_streaming_sources (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  movie_id            INTEGER NOT NULL REFERENCES movies(id) ON DELETE CASCADE,
  tmdb_id             INTEGER,
  source_type         TEXT NOT NULL CHECK (source_type IN ('cloudflare', 'internet_archive', 'direct')),
  ia_identifier       TEXT,
  cloudflare_uid      TEXT,
  video_filename      TEXT,
  playback_url        TEXT NOT NULL,
  video_format        TEXT NOT NULL DEFAULT 'mp4' CHECK (video_format IN ('mp4', 'hls', 'dash', 'webm', 'mkv')),
  duration_seconds    INTEGER,
  size_bytes          BIGINT,
  is_preferred        BOOLEAN NOT NULL DEFAULT FALSE,
  is_enabled          BOOLEAN NOT NULL DEFAULT TRUE,
  availability_status TEXT NOT NULL DEFAULT 'available'
    CHECK (availability_status IN ('available', 'unavailable', 'broken', 'processing')),
  verification_status TEXT NOT NULL DEFAULT 'pending_verification'
    CHECK (verification_status IN ('pending_verification', 'approved', 'rejected', 'revoked')),
  last_checked_at     TIMESTAMPTZ DEFAULT NOW(),
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (movie_id, source_type, playback_url)
);

CREATE INDEX IF NOT EXISTS idx_movie_sources_movie_id ON movie_streaming_sources(movie_id);
CREATE INDEX IF NOT EXISTS idx_movie_sources_ia_id    ON movie_streaming_sources(ia_identifier);
CREATE INDEX IF NOT EXISTS idx_movie_sources_pref     ON movie_streaming_sources(movie_id, is_preferred) WHERE is_preferred = TRUE;


-- ── 2. Internet Archive Imports & Rights Verification Ledger ─────────────────
CREATE TABLE IF NOT EXISTS internet_archive_imports (
  id                       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ia_identifier            TEXT NOT NULL UNIQUE,
  movie_id                 INTEGER REFERENCES movies(id) ON DELETE SET NULL,
  tmdb_id                  INTEGER,
  ia_title                 TEXT NOT NULL,
  ia_year                  INTEGER,
  ia_director              TEXT,
  runtime_minutes          INTEGER,
  source_url               TEXT NOT NULL,
  thumbnail_url            TEXT,
  selected_filename        TEXT,
  playback_url             TEXT,
  video_format             TEXT DEFAULT 'mp4',
  size_bytes               BIGINT DEFAULT 0,
  duration_seconds         INTEGER,
  -- Licensing & Copyright Verification (Rule 4: Default to Pending Verification)
  copyright_statement      TEXT,
  license_url              TEXT,
  rights_holder            TEXT,
  commercial_use_permitted BOOLEAN NOT NULL DEFAULT FALSE,
  redistribution_permitted BOOLEAN NOT NULL DEFAULT FALSE,
  geo_restrictions         TEXT[] NOT NULL DEFAULT '{}',
  match_confidence         DECIMAL(5,2) DEFAULT 0.0,
  verification_status      TEXT NOT NULL DEFAULT 'pending_verification'
    CHECK (verification_status IN ('pending_verification', 'approved', 'rejected', 'revoked')),
  admin_approved           BOOLEAN NOT NULL DEFAULT FALSE,
  verified_by              UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  verified_at              TIMESTAMPTZ,
  publication_status       TEXT NOT NULL DEFAULT 'Draft'
    CHECK (publication_status IN ('Draft', 'Published', 'Unpublished', 'Archived')),
  is_published             BOOLEAN NOT NULL DEFAULT FALSE,
  availability_status      TEXT NOT NULL DEFAULT 'available'
    CHECK (availability_status IN ('available', 'unavailable', 'broken')),
  cloudflare_transfer_uid  TEXT,
  last_synced_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at               TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at               TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_ia_imports_movie_id ON internet_archive_imports(movie_id);
CREATE INDEX IF NOT EXISTS idx_ia_imports_tmdb_id  ON internet_archive_imports(tmdb_id);
CREATE INDEX IF NOT EXISTS idx_ia_imports_status   ON internet_archive_imports(verification_status, is_published);


-- ── 3. Row-Level Security (RLS) Policies ─────────────────────────────────────
ALTER TABLE movie_streaming_sources  ENABLE ROW LEVEL SECURITY;
ALTER TABLE internet_archive_imports ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Approved published streaming sources are viewable" ON movie_streaming_sources;
CREATE POLICY "Approved published streaming sources are viewable"
  ON movie_streaming_sources FOR SELECT
  USING (is_enabled = TRUE AND verification_status = 'approved');

DROP POLICY IF EXISTS "Approved published IA imports are viewable" ON internet_archive_imports;
CREATE POLICY "Approved published IA imports are viewable"
  ON internet_archive_imports FOR SELECT
  USING (admin_approved = TRUE AND verification_status = 'approved' AND is_published = TRUE);

COMMENT ON TABLE movie_streaming_sources IS 'Multi-source playback registry supporting Cloudflare Stream, Internet Archive MP4, and direct streams';
COMMENT ON TABLE internet_archive_imports IS 'Internet Archive candidate imports and copyright/licensing verification ledger';
