-- =============================================================================
-- ViesMFlix Intelligent 9-Signal Recommendation Engine Migration
-- Safe, idempotent PostgreSQL migration for progressive viewing data storage
-- =============================================================================

BEGIN;

CREATE TABLE IF NOT EXISTS public.user_recommendation_signals (
    id BIGSERIAL PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    signal_type TEXT NOT NULL CHECK (
        signal_type IN ('watch', 'complete', 'like', 'watchlist', 'search', 'rate', 'skip')
    ),
    movie_id BIGINT,
    title TEXT,
    genres TEXT[] DEFAULT '{}',
    origin_country TEXT,
    original_language TEXT,
    completion_pct NUMERIC(5, 4),
    rating NUMERIC(3, 1),
    search_query TEXT,
    reason TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_user_rec_signals_user_type_created
    ON public.user_recommendation_signals (user_id, signal_type, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_user_rec_signals_movie
    ON public.user_recommendation_signals (movie_id)
    WHERE movie_id IS NOT NULL;

ALTER TABLE public.user_recommendation_signals ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE schemaname = 'public'
          AND tablename = 'user_recommendation_signals'
          AND policyname = 'user_rec_signals_owner_all'
    ) THEN
        CREATE POLICY user_rec_signals_owner_all
            ON public.user_recommendation_signals
            FOR ALL
            USING (auth.uid() = user_id)
            WITH CHECK (auth.uid() = user_id);
    END IF;
END $$;

COMMIT;
