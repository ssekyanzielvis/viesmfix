-- ============================================================================
-- ViesMFix: Engagement Tables Migration (Phase 1a)
-- Creates the 6 missing tables referenced by engagement.py endpoints
-- Plus playback_progress and user_player_preferences from streaming.py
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

-- ── 1. Comments ─────────────────────────────────────────────────────────────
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

CREATE INDEX IF NOT EXISTS idx_comments_movie ON public.comments(movie_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_comments_user ON public.comments(user_id);
CREATE INDEX IF NOT EXISTS idx_comments_status ON public.comments(status) WHERE status != 'deleted';
CREATE INDEX IF NOT EXISTS idx_comments_flagged ON public.comments(is_flagged) WHERE is_flagged = TRUE;


-- ── 2. Comment Reactions ────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.comment_reactions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    comment_id TEXT NOT NULL,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    reaction_type TEXT NOT NULL DEFAULT 'like'
        CHECK (reaction_type IN ('like', 'dislike', 'love', 'laugh', 'sad', 'angry')),
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    UNIQUE(comment_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_comment_reactions_comment ON public.comment_reactions(comment_id);


-- ── 3. Movie Ratings ────────────────────────────────────────────────────────
-- Note: schema.sql defines a `ratings` table. This `movie_ratings` table is
-- what engagement.py actually references. Both can coexist.
CREATE TABLE IF NOT EXISTS public.movie_ratings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    movie_id INTEGER NOT NULL REFERENCES public.movies(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    rating INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 5),
    review_text TEXT,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    UNIQUE(movie_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_movie_ratings_movie ON public.movie_ratings(movie_id);
CREATE INDEX IF NOT EXISTS idx_movie_ratings_user ON public.movie_ratings(user_id);


-- ── 4. Favorites ────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.favorites (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    movie_id INTEGER NOT NULL REFERENCES public.movies(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    UNIQUE(movie_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_favorites_user ON public.favorites(user_id);
CREATE INDEX IF NOT EXISTS idx_favorites_movie ON public.favorites(movie_id);


-- ── 5. Watch Later ──────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.watch_later (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    movie_id INTEGER NOT NULL REFERENCES public.movies(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    UNIQUE(movie_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_watch_later_user ON public.watch_later(user_id);


-- ── 6. Content Reports ─────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.reports (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    movie_id INTEGER NOT NULL REFERENCES public.movies(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    reason TEXT NOT NULL,
    details TEXT,
    status TEXT NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'reviewing', 'reviewed', 'dismissed', 'actioned')),
    reviewed_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    reviewed_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_reports_status ON public.reports(status) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS idx_reports_movie ON public.reports(movie_id);


-- ── 7. Playback Progress (resume watching) ──────────────────────────────────
-- Referenced by streaming.py PUT/GET /progress
CREATE TABLE IF NOT EXISTS public.playback_progress (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    movie_id INTEGER NOT NULL REFERENCES public.movies(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    current_position INTEGER NOT NULL DEFAULT 0,
    duration INTEGER NOT NULL DEFAULT 0,
    last_watched TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    UNIQUE(movie_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_playback_progress_user ON public.playback_progress(user_id, last_watched DESC);


-- ── 8. User Player Preferences ──────────────────────────────────────────────
-- Referenced by streaming.py GET/PUT /player-preferences
CREATE TABLE IF NOT EXISTS public.user_player_preferences (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE UNIQUE,
    preferences_json TEXT,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);


-- ── Row-Level Security ──────────────────────────────────────────────────────
ALTER TABLE public.comments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.comment_reactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.movie_ratings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.favorites ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.watch_later ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.playback_progress ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_player_preferences ENABLE ROW LEVEL SECURITY;

-- Comments: everyone can read visible comments, users manage their own
DROP POLICY IF EXISTS "Anyone can read visible comments" ON public.comments;
CREATE POLICY "Anyone can read visible comments"
    ON public.comments FOR SELECT
    USING (status = 'visible');

DROP POLICY IF EXISTS "Users can create comments" ON public.comments;
CREATE POLICY "Users can create comments"
    ON public.comments FOR INSERT
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update own comments" ON public.comments;
CREATE POLICY "Users can update own comments"
    ON public.comments FOR UPDATE
    USING (auth.uid() = user_id);

-- Comment reactions: users manage their own
DROP POLICY IF EXISTS "Anyone can read reactions" ON public.comment_reactions;
CREATE POLICY "Anyone can read reactions"
    ON public.comment_reactions FOR SELECT USING (TRUE);

DROP POLICY IF EXISTS "Users manage own reactions" ON public.comment_reactions;
CREATE POLICY "Users manage own reactions"
    ON public.comment_reactions FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

-- Movie ratings: everyone can read, users manage their own
DROP POLICY IF EXISTS "Anyone can read ratings" ON public.movie_ratings;
CREATE POLICY "Anyone can read ratings"
    ON public.movie_ratings FOR SELECT USING (TRUE);

DROP POLICY IF EXISTS "Users manage own ratings" ON public.movie_ratings;
CREATE POLICY "Users manage own ratings"
    ON public.movie_ratings FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

-- Favorites, watch_later, playback_progress, preferences: user-isolated
DROP POLICY IF EXISTS "Users manage own favorites" ON public.favorites;
CREATE POLICY "Users manage own favorites"
    ON public.favorites FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users manage own watch_later" ON public.watch_later;
CREATE POLICY "Users manage own watch_later"
    ON public.watch_later FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users manage own playback_progress" ON public.playback_progress;
CREATE POLICY "Users manage own playback_progress"
    ON public.playback_progress FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users manage own player preferences" ON public.user_player_preferences;
CREATE POLICY "Users manage own player preferences"
    ON public.user_player_preferences FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

-- Reports: users can create, only admins can read all (via service role)
DROP POLICY IF EXISTS "Users can create reports" ON public.reports;
CREATE POLICY "Users can create reports"
    ON public.reports FOR INSERT
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can read own reports" ON public.reports;
CREATE POLICY "Users can read own reports"
    ON public.reports FOR SELECT
    USING (auth.uid() = user_id);


-- ============================================================================
-- COMMENTS ON TABLES
-- ============================================================================
COMMENT ON TABLE public.comments IS 'User comments on movies with threading (parent_id), moderation status, and AI flagging';
COMMENT ON TABLE public.comment_reactions IS 'Emoji-style reactions on comments (like, love, laugh, etc.)';
COMMENT ON TABLE public.movie_ratings IS 'Numeric 0-10 ratings per user per movie';
COMMENT ON TABLE public.favorites IS 'User favorited movies (heart button)';
COMMENT ON TABLE public.watch_later IS 'User watch-later queue for movies';
COMMENT ON TABLE public.reports IS 'User-submitted content reports for moderation';
COMMENT ON TABLE public.playback_progress IS 'Resume-watching position per user per movie';
COMMENT ON TABLE public.user_player_preferences IS 'Per-user video player settings (subtitle language, playback speed, etc.)';


-- ============================================================================
-- ROLLBACK (Run only if rolling back this migration):
-- DROP TABLE IF EXISTS public.user_player_preferences;
-- DROP TABLE IF EXISTS public.playback_progress;
-- DROP TABLE IF EXISTS public.reports;
-- DROP TABLE IF EXISTS public.watch_later;
-- DROP TABLE IF EXISTS public.favorites;
-- DROP TABLE IF EXISTS public.movie_ratings;
-- DROP TABLE IF EXISTS public.comment_reactions;
-- DROP TABLE IF EXISTS public.comments;
-- ============================================================================
