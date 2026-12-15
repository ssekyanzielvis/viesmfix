-- ============================================================================
-- ViesMFix: TMDB TV Series Sync & Complete-Import Tracking Migration
-- Safe, additive, idempotent. Run after series_management_migration.sql.
-- ============================================================================

ALTER TABLE public.tv_series
    ADD COLUMN IF NOT EXISTS sync_status         TEXT NOT NULL DEFAULT 'idle',
    ADD COLUMN IF NOT EXISTS last_synced_at      TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS admin_locked_fields JSONB NOT NULL DEFAULT '[]'::jsonb;

ALTER TABLE public.seasons
    ADD COLUMN IF NOT EXISTS last_synced_at      TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS admin_locked_fields JSONB NOT NULL DEFAULT '[]'::jsonb;

ALTER TABLE public.episodes
    ADD COLUMN IF NOT EXISTS last_synced_at      TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS admin_locked_fields JSONB NOT NULL DEFAULT '[]'::jsonb;

CREATE TABLE IF NOT EXISTS public.tmdb_import_jobs (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tmdb_id           INTEGER NOT NULL,
    series_id         BIGINT REFERENCES public.tv_series(id) ON DELETE SET NULL,
    status            TEXT NOT NULL DEFAULT 'running'
                      CHECK (status IN ('running', 'completed', 'partial_failure', 'failed', 'cancelled')),
    total_seasons     INTEGER NOT NULL DEFAULT 0,
    completed_seasons INTEGER NOT NULL DEFAULT 0,
    failed_seasons    JSONB NOT NULL DEFAULT '[]'::jsonb,
    total_episodes    INTEGER NOT NULL DEFAULT 0,
    imported_episodes INTEGER NOT NULL DEFAULT 0,
    error_message     TEXT,
    created_by        UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.tmdb_sync_logs (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    series_id         BIGINT REFERENCES public.tv_series(id) ON DELETE CASCADE,
    tmdb_id           INTEGER NOT NULL,
    sync_mode         TEXT NOT NULL DEFAULT 'manual' CHECK (sync_mode IN ('manual', 'scheduled', 'complete_import')),
    status            TEXT NOT NULL DEFAULT 'success' CHECK (status IN ('success', 'partial_failure', 'failed')),
    seasons_added     INTEGER NOT NULL DEFAULT 0,
    episodes_added    INTEGER NOT NULL DEFAULT 0,
    episodes_updated  INTEGER NOT NULL DEFAULT 0,
    details           JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_tmdb_import_jobs_tmdb ON public.tmdb_import_jobs(tmdb_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_tmdb_sync_logs_series ON public.tmdb_sync_logs(series_id, created_at DESC);

ALTER TABLE public.tmdb_import_jobs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tmdb_sync_logs ENABLE ROW LEVEL SECURITY;
