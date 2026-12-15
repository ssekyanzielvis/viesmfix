-- ============================================================================
-- ViesMFix: Series Management & Bulk Episode Upload Migration
-- Safe, additive, idempotent migration. Preserves all existing tables & data.
-- ============================================================================

-- ── 1. Reconcile & Extend tv_series ─────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.tv_series (
    id                BIGSERIAL PRIMARY KEY,
    tmdb_id           INTEGER UNIQUE,
    title             TEXT NOT NULL,
    overview          TEXT,
    poster_path       TEXT,
    backdrop_path     TEXT,
    first_air_date    DATE,
    vote_average      NUMERIC(3,1),
    genres            JSONB DEFAULT '[]'::jsonb,
    number_of_seasons INTEGER DEFAULT 1,
    is_premium        BOOLEAN DEFAULT FALSE,
    created_at        TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.tv_series
    ADD COLUMN IF NOT EXISTS slug               TEXT,
    ADD COLUMN IF NOT EXISTS description        TEXT,
    ADD COLUMN IF NOT EXISTS release_date       DATE,
    ADD COLUMN IF NOT EXISTS language           TEXT,
    ADD COLUMN IF NOT EXISTS country            TEXT,
    ADD COLUMN IF NOT EXISTS poster_url         TEXT,
    ADD COLUMN IF NOT EXISTS banner_url         TEXT,
    ADD COLUMN IF NOT EXISTS trailer_url        TEXT,
    ADD COLUMN IF NOT EXISTS background_url     TEXT,
    ADD COLUMN IF NOT EXISTS cast_crew          JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS content_rating     TEXT DEFAULT 'PG-13',
    ADD COLUMN IF NOT EXISTS tags               TEXT,
    ADD COLUMN IF NOT EXISTS streaming_quality  TEXT DEFAULT 'HD',
    ADD COLUMN IF NOT EXISTS watch_status       TEXT DEFAULT 'Ongoing',
    ADD COLUMN IF NOT EXISTS is_featured        BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS is_published       BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS publication_status TEXT NOT NULL DEFAULT 'Draft',
    ADD COLUMN IF NOT EXISTS is_archived        BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS rights_verified    BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS extended_metadata  JSONB DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS updated_at         TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE UNIQUE INDEX IF NOT EXISTS idx_tv_series_slug
    ON public.tv_series(slug) WHERE slug IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_tv_series_published
    ON public.tv_series(is_published, is_archived, created_at DESC);

-- ── 2. Seasons Table ────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.seasons (
    id                 BIGSERIAL PRIMARY KEY,
    tv_series_id       BIGINT NOT NULL REFERENCES public.tv_series(id) ON DELETE CASCADE,
    season_number      INTEGER NOT NULL CHECK (season_number >= 0),
    title              TEXT NOT NULL DEFAULT 'Season 1',
    description        TEXT,
    poster_url         TEXT,
    air_date           DATE,
    tmdb_season_id     INTEGER,
    is_published       BOOLEAN NOT NULL DEFAULT FALSE,
    publication_status TEXT NOT NULL DEFAULT 'Draft',
    is_archived        BOOLEAN NOT NULL DEFAULT FALSE,
    created_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(tv_series_id, season_number)
);

CREATE INDEX IF NOT EXISTS idx_seasons_series
    ON public.seasons(tv_series_id, season_number);
CREATE INDEX IF NOT EXISTS idx_seasons_published
    ON public.seasons(tv_series_id, is_published, is_archived);

-- ── 3. Reconcile & Extend episodes ──────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.episodes (
    id              BIGSERIAL PRIMARY KEY,
    series_id       BIGINT NOT NULL REFERENCES public.tv_series(id) ON DELETE CASCADE,
    season_number   INTEGER NOT NULL,
    episode_number  INTEGER NOT NULL,
    title           TEXT NOT NULL,
    overview        TEXT,
    still_path      TEXT,
    air_date        DATE,
    runtime_minutes INTEGER,
    stream_id       BIGINT,
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(series_id, season_number, episode_number)
);

ALTER TABLE public.episodes
    ADD COLUMN IF NOT EXISTS season_id          BIGINT REFERENCES public.seasons(id) ON DELETE CASCADE,
    ADD COLUMN IF NOT EXISTS slug               TEXT,
    ADD COLUMN IF NOT EXISTS description        TEXT,
    ADD COLUMN IF NOT EXISTS duration           INTEGER,
    ADD COLUMN IF NOT EXISTS thumbnail_url      TEXT,
    ADD COLUMN IF NOT EXISTS video_url          TEXT,
    ADD COLUMN IF NOT EXISTS tmdb_episode_id    INTEGER,
    ADD COLUMN IF NOT EXISTS sort_order         INTEGER NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS upload_status      TEXT NOT NULL DEFAULT 'draft',
    ADD COLUMN IF NOT EXISTS publication_status TEXT NOT NULL DEFAULT 'Draft',
    ADD COLUMN IF NOT EXISTS is_published       BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS is_archived        BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS rights_verified    BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS is_premium         BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS extended_metadata  JSONB DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS updated_at         TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- Backfill season_id for any pre-existing episodes that only had series_id + season_number
INSERT INTO public.seasons (tv_series_id, season_number, title)
SELECT DISTINCT e.series_id, e.season_number, 'Season ' || e.season_number::text
FROM public.episodes e
WHERE e.season_id IS NULL
  AND e.series_id IS NOT NULL
  AND e.season_number IS NOT NULL
ON CONFLICT (tv_series_id, season_number) DO NOTHING;

UPDATE public.episodes e
SET season_id = s.id
FROM public.seasons s
WHERE e.season_id IS NULL
  AND s.tv_series_id = e.series_id
  AND s.season_number = e.season_number;

CREATE UNIQUE INDEX IF NOT EXISTS idx_episodes_season_ep_num
    ON public.episodes(season_id, episode_number)
    WHERE season_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_episodes_season_order
    ON public.episodes(season_id, sort_order, episode_number);
CREATE INDEX IF NOT EXISTS idx_episodes_series_pub
    ON public.episodes(series_id, is_published, is_archived, season_number, episode_number);

-- ── 4. Episode Video Sources ────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.episode_video_sources (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    episode_id       BIGINT NOT NULL REFERENCES public.episodes(id) ON DELETE CASCADE,
    source_type      TEXT NOT NULL DEFAULT 'cloudflare_stream'
                     CHECK (source_type IN ('cloudflare_stream', 'cloudflare_r2', 'internet_archive', 'external_hls', 'external_mp4', 'local')),
    cloudflare_uid   TEXT,
    r2_object_key    TEXT,
    stream_url       TEXT,
    hls_url          TEXT,
    quality          TEXT DEFAULT '1080p',
    format           TEXT DEFAULT 'mp4',
    duration_seconds INTEGER,
    size_bytes       BIGINT,
    is_primary       BOOLEAN NOT NULL DEFAULT TRUE,
    status           TEXT NOT NULL DEFAULT 'draft'
                     CHECK (status IN ('draft', 'initiated', 'uploading', 'uploaded', 'processing', 'ready', 'failed', 'archived')),
    error_message    TEXT,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_ep_sources_episode ON public.episode_video_sources(episode_id);
CREATE INDEX IF NOT EXISTS idx_ep_sources_cf_uid  ON public.episode_video_sources(cloudflare_uid) WHERE cloudflare_uid IS NOT NULL;

-- ── 5. Bulk Episode Upload Jobs ─────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.episode_upload_jobs (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    series_id       BIGINT NOT NULL REFERENCES public.tv_series(id) ON DELETE CASCADE,
    season_id       BIGINT REFERENCES public.seasons(id) ON DELETE SET NULL,
    created_by      UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    total_files     INTEGER NOT NULL DEFAULT 0,
    completed_files INTEGER NOT NULL DEFAULT 0,
    failed_files    INTEGER NOT NULL DEFAULT 0,
    status          TEXT NOT NULL DEFAULT 'created'
                    CHECK (status IN ('created', 'uploading', 'processing', 'completed', 'partial_failure', 'failed', 'cancelled')),
    metadata        JSONB DEFAULT '{}'::jsonb,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_ep_upload_jobs_series ON public.episode_upload_jobs(series_id, created_at DESC);

-- ── 6. Extend upload_sessions & video_assets for Episodes ───────────────────
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'upload_sessions') THEN
        ALTER TABLE public.upload_sessions ALTER COLUMN movie_id DROP NOT NULL;
        ALTER TABLE public.upload_sessions
            ADD COLUMN IF NOT EXISTS episode_id    BIGINT REFERENCES public.episodes(id) ON DELETE CASCADE,
            ADD COLUMN IF NOT EXISTS upload_job_id UUID REFERENCES public.episode_upload_jobs(id) ON DELETE SET NULL,
            ADD COLUMN IF NOT EXISTS provider      TEXT NOT NULL DEFAULT 'cloudflare_stream',
            ADD COLUMN IF NOT EXISTS r2_object_key TEXT;
        CREATE INDEX IF NOT EXISTS idx_upload_sessions_episode ON public.upload_sessions(episode_id) WHERE episode_id IS NOT NULL;
        CREATE INDEX IF NOT EXISTS idx_upload_sessions_job ON public.upload_sessions(upload_job_id) WHERE upload_job_id IS NOT NULL;
    END IF;

    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'video_assets') THEN
        ALTER TABLE public.video_assets ALTER COLUMN movie_id DROP NOT NULL;
        ALTER TABLE public.video_assets
            ADD COLUMN IF NOT EXISTS episode_id BIGINT REFERENCES public.episodes(id) ON DELETE CASCADE;
        CREATE INDEX IF NOT EXISTS idx_video_assets_episode ON public.video_assets(episode_id) WHERE episode_id IS NOT NULL;
    END IF;
END $$;

-- ── 7. Series & Episode Favorites ───────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.series_favorites (
    id         BIGSERIAL PRIMARY KEY,
    user_id    UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    series_id  BIGINT NOT NULL REFERENCES public.tv_series(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(user_id, series_id)
);

CREATE TABLE IF NOT EXISTS public.episode_favorites (
    id         BIGSERIAL PRIMARY KEY,
    user_id    UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    episode_id BIGINT NOT NULL REFERENCES public.episodes(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(user_id, episode_id)
);

CREATE INDEX IF NOT EXISTS idx_series_fav_user  ON public.series_favorites(user_id);
CREATE INDEX IF NOT EXISTS idx_episode_fav_user ON public.episode_favorites(user_id);

-- ── 8. Row-Level Security ───────────────────────────────────────────────────
ALTER TABLE public.tv_series ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.seasons ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.episodes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.episode_video_sources ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.episode_upload_jobs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.series_favorites ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.episode_favorites ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read published series" ON public.tv_series;
CREATE POLICY "Public read published series"
    ON public.tv_series FOR SELECT
    USING (is_published = TRUE AND is_archived = FALSE);

DROP POLICY IF EXISTS "Public read published seasons" ON public.seasons;
CREATE POLICY "Public read published seasons"
    ON public.seasons FOR SELECT
    USING (is_published = TRUE AND is_archived = FALSE);

DROP POLICY IF EXISTS "Public read published episodes" ON public.episodes;
CREATE POLICY "Public read published episodes"
    ON public.episodes FOR SELECT
    USING (is_published = TRUE AND is_archived = FALSE);

DROP POLICY IF EXISTS "Users manage own series favorites" ON public.series_favorites;
CREATE POLICY "Users manage own series favorites"
    ON public.series_favorites FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users manage own episode favorites" ON public.episode_favorites;
CREATE POLICY "Users manage own episode favorites"
    ON public.episode_favorites FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);
