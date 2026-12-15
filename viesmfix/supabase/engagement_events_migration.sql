-- Engagement event log (additive). Server-timestamped, idempotent via (user_id, idempotency_key).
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

CREATE TABLE IF NOT EXISTS public.engagement_events (
    id BIGSERIAL PRIMARY KEY,
    idempotency_key TEXT NOT NULL,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    event_type TEXT NOT NULL,
    movie_id INTEGER REFERENCES public.movies(id) ON DELETE SET NULL,
    content_external_id TEXT,
    content_type TEXT NOT NULL DEFAULT 'movie',
    session_id TEXT,
    position_seconds INTEGER,
    watched_seconds INTEGER,
    platform TEXT,
    app_version TEXT,
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    client_ts TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, idempotency_key)
);

CREATE INDEX IF NOT EXISTS idx_eng_events_type_time ON public.engagement_events(event_type, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_eng_events_movie ON public.engagement_events(movie_id, event_type, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_eng_events_session ON public.engagement_events(session_id);

ALTER TABLE public.engagement_events ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can insert own engagement events" ON public.engagement_events;
CREATE POLICY "Users can insert own engagement events"
    ON public.engagement_events FOR INSERT
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can read own engagement events" ON public.engagement_events;
CREATE POLICY "Users can read own engagement events"
    ON public.engagement_events FOR SELECT
    USING (auth.uid() = user_id OR auth.role() = 'service_role');

-- ROLLBACK: DROP TABLE IF EXISTS public.engagement_events;
