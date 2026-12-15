-- ============================================================================
-- ViesMFix: Comment Moderation Audit Log Migration
-- Non-destructive, additive, and compatible whether comments.id is UUID or BIGINT
-- ============================================================================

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

CREATE TABLE IF NOT EXISTS public.comments (
    id BIGSERIAL PRIMARY KEY,
    movie_id INTEGER NOT NULL REFERENCES public.movies(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    content TEXT NOT NULL,
    parent_id BIGINT,
    is_pinned BOOLEAN NOT NULL DEFAULT FALSE,
    is_flagged BOOLEAN NOT NULL DEFAULT FALSE,
    ai_flag_reason TEXT,
    status TEXT NOT NULL DEFAULT 'visible'
        CHECK (status IN ('visible', 'hidden', 'deleted', 'pending')),
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.comment_moderation_log (
    id BIGSERIAL PRIMARY KEY,
    comment_id TEXT NOT NULL,
    admin_id TEXT,
    previous_status TEXT,
    new_status TEXT NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_comment_mod_log_comment
    ON public.comment_moderation_log(comment_id, created_at DESC);

ALTER TABLE public.comment_moderation_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Service role manages comment moderation log" ON public.comment_moderation_log;
CREATE POLICY "Service role manages comment moderation log"
    ON public.comment_moderation_log FOR ALL
    USING (auth.role() = 'service_role')
    WITH CHECK (auth.role() = 'service_role');

-- ROLLBACK: DROP TABLE IF EXISTS public.comment_moderation_log;
