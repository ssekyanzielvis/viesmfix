-- ============================================================================
-- ViesMFix: Analytics Rollup Tables Migration (Phase 1b)
-- Creates aggregation tables for CMS real-data dashboards.
-- Non-destructive, additive. Preserves all existing tables and data.
-- ============================================================================

-- ── 0. Ensure movies table exists if run before schema.sql ──────────────────
CREATE TABLE IF NOT EXISTS public.movies (
    id INTEGER PRIMARY KEY,
    title TEXT NOT NULL,
    overview TEXT,
    poster_path TEXT,
    backdrop_path TEXT,
    release_date DATE,
    vote_average DECIMAL(3,1),
    vote_count INTEGER,
    popularity DECIMAL(10,3),
    genres JSONB,
    runtime INTEGER,
    cached_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- ── 1. Daily Engagement Rollups ─────────────────────────────────────────────
-- Aggregated daily platform-wide metrics for CMS dashboard
CREATE TABLE IF NOT EXISTS public.engagement_daily_rollups (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    date DATE NOT NULL,
    total_views INTEGER NOT NULL DEFAULT 0,
    unique_viewers INTEGER NOT NULL DEFAULT 0,
    total_watch_seconds BIGINT NOT NULL DEFAULT 0,
    total_comments INTEGER NOT NULL DEFAULT 0,
    total_ratings INTEGER NOT NULL DEFAULT 0,
    total_favorites INTEGER NOT NULL DEFAULT 0,
    total_signups INTEGER NOT NULL DEFAULT 0,
    total_feedback INTEGER NOT NULL DEFAULT 0,
    avg_session_seconds INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    UNIQUE(date)
);

CREATE INDEX IF NOT EXISTS idx_engagement_rollups_date ON public.engagement_daily_rollups(date DESC);


-- ── 2. Per-Content Performance ──────────────────────────────────────────────
-- Aggregated daily metrics per content item (movies, multimedia)
CREATE TABLE IF NOT EXISTS public.content_performance (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    movie_id INTEGER REFERENCES public.movies(id) ON DELETE SET NULL,
    content_external_id TEXT,
    content_type TEXT NOT NULL DEFAULT 'movie',
    date DATE NOT NULL,
    view_count INTEGER NOT NULL DEFAULT 0,
    unique_viewers INTEGER NOT NULL DEFAULT 0,
    total_watch_seconds BIGINT NOT NULL DEFAULT 0,
    completion_count INTEGER NOT NULL DEFAULT 0,
    avg_watch_percent DECIMAL(5,2) NOT NULL DEFAULT 0.00,
    likes_count INTEGER NOT NULL DEFAULT 0,
    comments_count INTEGER NOT NULL DEFAULT 0,
    ratings_sum DECIMAL(10,1) NOT NULL DEFAULT 0.0,
    ratings_count INTEGER NOT NULL DEFAULT 0
);

-- Expressions are not allowed in table-level UNIQUE constraints; use a unique index.
CREATE UNIQUE INDEX IF NOT EXISTS uq_content_perf_item_date
    ON public.content_performance (COALESCE(movie_id, -1), COALESCE(content_external_id, ''), date);

CREATE INDEX IF NOT EXISTS idx_content_perf_movie_date ON public.content_performance(movie_id, date DESC);
CREATE INDEX IF NOT EXISTS idx_content_perf_date ON public.content_performance(date DESC);
CREATE INDEX IF NOT EXISTS idx_content_perf_views ON public.content_performance(view_count DESC);


-- ── 3. Search Analytics ─────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.search_analytics (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    query TEXT NOT NULL,
    user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    results_count INTEGER NOT NULL DEFAULT 0,
    clicked_result_id TEXT,
    content_type TEXT,
    device_platform TEXT,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_search_analytics_created ON public.search_analytics(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_search_analytics_query ON public.search_analytics(query);


-- ── Row-Level Security ──────────────────────────────────────────────────────
ALTER TABLE public.engagement_daily_rollups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.content_performance ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.search_analytics ENABLE ROW LEVEL SECURITY;

-- Rollup tables: read-only access for service role / admin endpoints.
DROP POLICY IF EXISTS "Service role manages daily rollups" ON public.engagement_daily_rollups;
CREATE POLICY "Service role manages daily rollups"
    ON public.engagement_daily_rollups FOR ALL
    USING (auth.role() = 'service_role')
    WITH CHECK (auth.role() = 'service_role');

DROP POLICY IF EXISTS "Service role manages content performance" ON public.content_performance;
CREATE POLICY "Service role manages content performance"
    ON public.content_performance FOR ALL
    USING (auth.role() = 'service_role')
    WITH CHECK (auth.role() = 'service_role');

-- Search analytics: users can insert their own
DROP POLICY IF EXISTS "Users can log searches" ON public.search_analytics;
CREATE POLICY "Users can log searches"
    ON public.search_analytics FOR INSERT
    WITH CHECK (auth.uid() = user_id OR user_id IS NULL);


-- ============================================================================
-- COMMENTS
-- ============================================================================
COMMENT ON TABLE public.engagement_daily_rollups IS 'Daily aggregated engagement KPIs for CMS dashboard (views, watch time, signups, etc.)';
COMMENT ON TABLE public.content_performance IS 'Per-content daily performance metrics (views, completion rate, ratings)';
COMMENT ON TABLE public.search_analytics IS 'User search queries and click-through tracking for discovery optimization';


-- ============================================================================
-- ROLLBACK:
-- DROP TABLE IF EXISTS public.search_analytics;
-- DROP TABLE IF EXISTS public.content_performance;
-- DROP TABLE IF EXISTS public.engagement_daily_rollups;
-- ============================================================================
