-- ============================================================================
-- ViesMFlix TV Series Discovery, Season Management & Episode Playback Migration
-- Phase 2: Complete TV Series & Episodic Ecosystem Consolidation
-- Safe, additive, idempotent migration. Preserves all existing tables & data.
-- ============================================================================

-- ── 1. Canonical Content Type on Movies ─────────────────────────────────────
ALTER TABLE public.movies
    ADD COLUMN IF NOT EXISTS content_type TEXT NOT NULL DEFAULT 'movie';

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint 
        WHERE conname = 'chk_movies_content_type' 
          AND conrelid = 'public.movies'::regclass
    ) THEN
        ALTER TABLE public.movies
            ADD CONSTRAINT chk_movies_content_type
            CHECK (content_type IN ('movie', 'animated_movie', 'documentary_movie', 'tv_special'));
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_movies_content_type ON public.movies(content_type);

-- ── 2. Extend tv_series for Full Production Specification ───────────────────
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
    ADD COLUMN IF NOT EXISTS content_type         TEXT NOT NULL DEFAULT 'tv_series',
    ADD COLUMN IF NOT EXISTS slug                 TEXT,
    ADD COLUMN IF NOT EXISTS description          TEXT,
    ADD COLUMN IF NOT EXISTS tagline              TEXT DEFAULT '',
    ADD COLUMN IF NOT EXISTS tmdb_status          TEXT DEFAULT '',
    ADD COLUMN IF NOT EXISTS release_date         DATE,
    ADD COLUMN IF NOT EXISTS first_air_date       DATE,
    ADD COLUMN IF NOT EXISTS last_air_date        DATE,
    ADD COLUMN IF NOT EXISTS next_episode_to_air  JSONB DEFAULT NULL,
    ADD COLUMN IF NOT EXISTS episode_run_time     INTEGER[] DEFAULT '{}',
    ADD COLUMN IF NOT EXISTS created_by           JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS networks             JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS production_companies JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS origin_country       TEXT[] DEFAULT '{}',
    ADD COLUMN IF NOT EXISTS external_ids         JSONB DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS images               JSONB DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS language             TEXT,
    ADD COLUMN IF NOT EXISTS languages            TEXT[] DEFAULT '{English}',
    ADD COLUMN IF NOT EXISTS country              TEXT,
    ADD COLUMN IF NOT EXISTS poster_url           TEXT,
    ADD COLUMN IF NOT EXISTS banner_url           TEXT,
    ADD COLUMN IF NOT EXISTS trailer_url          TEXT DEFAULT '',
    ADD COLUMN IF NOT EXISTS videos               JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS background_url       TEXT,
    ADD COLUMN IF NOT EXISTS cast_crew            JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS content_rating       TEXT DEFAULT 'TV-14',
    ADD COLUMN IF NOT EXISTS streaming_quality    TEXT DEFAULT 'HD',
    ADD COLUMN IF NOT EXISTS watch_status         TEXT DEFAULT 'Ongoing',
    ADD COLUMN IF NOT EXISTS in_production        BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS is_featured          BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS is_premium           BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS is_published         BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS publication_status   TEXT NOT NULL DEFAULT 'Draft',
    ADD COLUMN IF NOT EXISTS is_archived          BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS rights_verified      BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS sync_status          TEXT NOT NULL DEFAULT 'synced',
    ADD COLUMN IF NOT EXISTS last_synced_at       TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS admin_locked_fields  TEXT[] DEFAULT '{}',
    ADD COLUMN IF NOT EXISTS extended_metadata    JSONB DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS updated_at           TIMESTAMPTZ NOT NULL DEFAULT NOW();

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint 
        WHERE conname = 'chk_tv_series_content_type' 
          AND conrelid = 'public.tv_series'::regclass
    ) THEN
        ALTER TABLE public.tv_series
            ADD CONSTRAINT chk_tv_series_content_type
            CHECK (content_type IN ('tv_series', 'miniseries', 'animated_series', 'anime_series', 'documentary_series', 'multipart_content', 'tv_special'));
    END IF;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS idx_tv_series_tmdb_id_unique
    ON public.tv_series(tmdb_id) WHERE tmdb_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_tv_series_slug
    ON public.tv_series(slug) WHERE slug IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_tv_series_content_type
    ON public.tv_series(content_type);
CREATE INDEX IF NOT EXISTS idx_tv_series_published
    ON public.tv_series(is_published, is_archived, created_at DESC);

-- ── 3. Extend seasons Table ──────────────────────────────────────────────────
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

ALTER TABLE public.seasons
    ADD COLUMN IF NOT EXISTS is_specials         BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS vote_average        NUMERIC(4,2),
    ADD COLUMN IF NOT EXISTS episode_count       INTEGER DEFAULT 0,
    ADD COLUMN IF NOT EXISTS images              JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS last_synced_at      TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS admin_locked_fields TEXT[] DEFAULT '{}',
    ADD COLUMN IF NOT EXISTS updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- Automatically mark season 0 as specials
UPDATE public.seasons SET is_specials = TRUE WHERE season_number = 0 AND is_specials = FALSE;

CREATE INDEX IF NOT EXISTS idx_seasons_series_specials
    ON public.seasons(tv_series_id, is_specials, season_number);

-- ── 4. Extend episodes Table ─────────────────────────────────────────────────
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
    ADD COLUMN IF NOT EXISTS season_id            BIGINT REFERENCES public.seasons(id) ON DELETE CASCADE,
    ADD COLUMN IF NOT EXISTS slug                 TEXT,
    ADD COLUMN IF NOT EXISTS description          TEXT,
    ADD COLUMN IF NOT EXISTS duration             INTEGER,
    ADD COLUMN IF NOT EXISTS thumbnail_url        TEXT,
    ADD COLUMN IF NOT EXISTS still_url            TEXT,
    ADD COLUMN IF NOT EXISTS video_url            TEXT,
    ADD COLUMN IF NOT EXISTS tmdb_episode_id      INTEGER,
    ADD COLUMN IF NOT EXISTS sort_order           INTEGER NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS production_code      TEXT DEFAULT '',
    ADD COLUMN IF NOT EXISTS vote_average         NUMERIC(4,2),
    ADD COLUMN IF NOT EXISTS vote_count           INTEGER DEFAULT 0,
    ADD COLUMN IF NOT EXISTS guest_stars          JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS crew                 JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS intro_start_sec      INTEGER,
    ADD COLUMN IF NOT EXISTS intro_end_sec        INTEGER,
    ADD COLUMN IF NOT EXISTS recap_start_sec      INTEGER,
    ADD COLUMN IF NOT EXISTS recap_end_sec        INTEGER,
    ADD COLUMN IF NOT EXISTS credits_start_sec    INTEGER,
    ADD COLUMN IF NOT EXISTS availability_override TEXT DEFAULT 'auto',
    ADD COLUMN IF NOT EXISTS release_scheduled_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS upload_status        TEXT NOT NULL DEFAULT 'draft',
    ADD COLUMN IF NOT EXISTS publication_status   TEXT NOT NULL DEFAULT 'Draft',
    ADD COLUMN IF NOT EXISTS is_published         BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS is_archived          BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS rights_verified      BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS is_premium           BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS last_synced_at       TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS admin_locked_fields  TEXT[] DEFAULT '{}',
    ADD COLUMN IF NOT EXISTS extended_metadata    JSONB DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS updated_at           TIMESTAMPTZ NOT NULL DEFAULT NOW();

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint 
        WHERE conname = 'chk_episodes_avail_override' 
          AND conrelid = 'public.episodes'::regclass
    ) THEN
        ALTER TABLE public.episodes
            ADD CONSTRAINT chk_episodes_avail_override
            CHECK (availability_override IN ('auto', 'coming_soon', 'not_available', 'temporarily_unavailable'));
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_episodes_markers
    ON public.episodes(id, intro_start_sec, intro_end_sec, credits_start_sec);
CREATE INDEX IF NOT EXISTS idx_episodes_schedule
    ON public.episodes(series_id, air_date, release_scheduled_at);

-- ── 5. Episode Subtitles Table ───────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.episode_subtitles (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    episode_id     BIGINT NOT NULL REFERENCES public.episodes(id) ON DELETE CASCADE,
    language_code  TEXT NOT NULL DEFAULT 'en',
    language_label TEXT NOT NULL DEFAULT 'English',
    format         TEXT NOT NULL DEFAULT 'vtt' CHECK (format IN ('vtt', 'srt')),
    subtitle_url   TEXT NOT NULL,
    is_default     BOOLEAN NOT NULL DEFAULT FALSE,
    is_forced      BOOLEAN NOT NULL DEFAULT FALSE,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(episode_id, language_code, format)
);

CREATE INDEX IF NOT EXISTS idx_subtitles_episode ON public.episode_subtitles(episode_id);

-- ── 6. Episode Audio Tracks Table ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.episode_audio_tracks (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    episode_id     BIGINT NOT NULL REFERENCES public.episodes(id) ON DELETE CASCADE,
    language_code  TEXT NOT NULL DEFAULT 'en',
    language_label TEXT NOT NULL DEFAULT 'English',
    channel_layout TEXT NOT NULL DEFAULT '2.0',
    codec          TEXT NOT NULL DEFAULT 'aac',
    is_default     BOOLEAN NOT NULL DEFAULT TRUE,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_audio_tracks_episode ON public.episode_audio_tracks(episode_id);

-- ── 7. Episode Playback Progress (Anti-Abuse & Auto-Advance) ─────────────────
CREATE TABLE IF NOT EXISTS public.episode_playback_progress (
    id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id                 UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    series_id               BIGINT NOT NULL REFERENCES public.tv_series(id) ON DELETE CASCADE,
    season_id               BIGINT NOT NULL REFERENCES public.seasons(id) ON DELETE CASCADE,
    episode_id              BIGINT NOT NULL REFERENCES public.episodes(id) ON DELETE CASCADE,
    progress_seconds        INTEGER NOT NULL DEFAULT 0,
    total_seconds           INTEGER NOT NULL DEFAULT 0,
    actual_watched_seconds  INTEGER NOT NULL DEFAULT 0,
    completed               BOOLEAN NOT NULL DEFAULT FALSE,
    marked_watched_manually BOOLEAN NOT NULL DEFAULT FALSE,
    watched_at              TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at              TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(user_id, episode_id)
);

CREATE INDEX IF NOT EXISTS idx_ep_progress_user_recent
    ON public.episode_playback_progress(user_id, watched_at DESC);
CREATE INDEX IF NOT EXISTS idx_ep_progress_series
    ON public.episode_playback_progress(user_id, series_id, completed);

-- ── 8. Series & Episode User Ratings ─────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.series_user_ratings (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id    UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    series_id  BIGINT NOT NULL REFERENCES public.tv_series(id) ON DELETE CASCADE,
    episode_id BIGINT REFERENCES public.episodes(id) ON DELETE CASCADE,
    rating     INTEGER NOT NULL CHECK (rating >= 1 AND rating <= 10),
    review     TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_series_rating_user_series
    ON public.series_user_ratings(user_id, series_id) WHERE episode_id IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_series_rating_user_episode
    ON public.series_user_ratings(user_id, episode_id) WHERE episode_id IS NOT NULL;

-- ── 9. Offline Downloads Hierarchical Grouping ──────────────────────────────
ALTER TABLE public.download_records
    ADD COLUMN IF NOT EXISTS series_id      BIGINT REFERENCES public.tv_series(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS season_id      BIGINT REFERENCES public.seasons(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS season_number  INTEGER,
    ADD COLUMN IF NOT EXISTS episode_number INTEGER;

CREATE INDEX IF NOT EXISTS idx_downloads_series_group
    ON public.download_records(user_id, series_id, season_number, episode_number);

-- ── 10. Row Level Security Policies ──────────────────────────────────────────
ALTER TABLE public.episode_subtitles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.episode_audio_tracks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.episode_playback_progress ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.series_user_ratings ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    DROP POLICY IF EXISTS "Public can view subtitles of published episodes" ON public.episode_subtitles;
    CREATE POLICY "Public can view subtitles of published episodes"
        ON public.episode_subtitles FOR SELECT
        USING (EXISTS (
            SELECT 1 FROM public.episodes e 
            WHERE e.id = episode_subtitles.episode_id 
              AND e.is_published = TRUE 
              AND e.is_archived = FALSE
        ));

    DROP POLICY IF EXISTS "Public can view audio tracks of published episodes" ON public.episode_audio_tracks;
    CREATE POLICY "Public can view audio tracks of published episodes"
        ON public.episode_audio_tracks FOR SELECT
        USING (EXISTS (
            SELECT 1 FROM public.episodes e 
            WHERE e.id = episode_audio_tracks.episode_id 
              AND e.is_published = TRUE 
              AND e.is_archived = FALSE
        ));

    DROP POLICY IF EXISTS "Users can view and manage their own progress" ON public.episode_playback_progress;
    CREATE POLICY "Users can view and manage their own progress"
        ON public.episode_playback_progress FOR ALL
        USING (auth.uid() = user_id)
        WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "Users can view and manage their own ratings" ON public.series_user_ratings;
    CREATE POLICY "Users can view and manage their own ratings"
        ON public.series_user_ratings FOR ALL
        USING (auth.uid() = user_id)
        WITH CHECK (auth.uid() = user_id);
END $$;
