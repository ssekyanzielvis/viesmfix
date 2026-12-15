-- ============================================================================
-- ViesMFlix Entertainment Community & Moderation Ecosystem Migration
-- Additive & idempotent (preserves all existing reviews, ratings, comments,
-- watchlists, and moderation_audit_migration tables).
-- ============================================================================

BEGIN;

-- 1. Public profile extensions on public.profiles
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS bio TEXT DEFAULT '',
  ADD COLUMN IF NOT EXISTS is_public BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS favorite_genres JSONB DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS community_badge TEXT DEFAULT 'Member';

-- 2. Follow Graph (Follow other users)
CREATE TABLE IF NOT EXISTS public.user_follows (
  follower_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  following_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (follower_id, following_id),
  CHECK (follower_id <> following_id)
);
CREATE INDEX IF NOT EXISTS idx_user_follows_following ON public.user_follows (following_id, created_at DESC);

-- 3. User Safety Blocks / Mutes
CREATE TABLE IF NOT EXISTS public.user_blocks (
  blocker_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  blocked_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (blocker_id, blocked_id),
  CHECK (blocker_id <> blocked_id)
);

-- 4. Public Movie & Series Collections (e.g. Best African Movies, Top 20 Psychological Thrillers)
CREATE TABLE IF NOT EXISTS public.community_collections (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  curator_name TEXT NOT NULL DEFAULT 'ViesMFlix Community',
  title TEXT NOT NULL,
  description TEXT DEFAULT '',
  category TEXT NOT NULL DEFAULT 'curated',
  cover_poster_url TEXT,
  is_public BOOLEAN NOT NULL DEFAULT TRUE,
  is_featured BOOLEAN NOT NULL DEFAULT FALSE,
  likes_count INTEGER NOT NULL DEFAULT 0,
  items_count INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'visible' CHECK (status IN ('visible', 'pending_review', 'hidden', 'deleted')),
  moderation_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_community_collections_public ON public.community_collections (is_public, status, likes_count DESC, created_at DESC);

CREATE TABLE IF NOT EXISTS public.community_collection_items (
  id BIGSERIAL PRIMARY KEY,
  collection_id UUID NOT NULL REFERENCES public.community_collections(id) ON DELETE CASCADE,
  content_id INTEGER NOT NULL,
  content_type TEXT NOT NULL DEFAULT 'movie' CHECK (content_type IN ('movie', 'series')),
  title TEXT NOT NULL,
  poster_path TEXT,
  release_year TEXT,
  curator_note TEXT DEFAULT '',
  position INTEGER NOT NULL DEFAULT 0,
  added_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (collection_id, content_id, content_type)
);
CREATE INDEX IF NOT EXISTS idx_community_collection_items_col ON public.community_collection_items (collection_id, position ASC, added_at DESC);

-- 5. Threaded Discussions around Movies & Series
CREATE TABLE IF NOT EXISTS public.community_discussions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  author_name TEXT NOT NULL DEFAULT 'Viewer',
  content_id INTEGER,
  content_type TEXT NOT NULL DEFAULT 'movie' CHECK (content_type IN ('movie', 'series', 'general')),
  content_title TEXT,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  tags JSONB NOT NULL DEFAULT '[]'::jsonb,
  contains_spoilers BOOLEAN NOT NULL DEFAULT FALSE,
  is_pinned BOOLEAN NOT NULL DEFAULT FALSE,
  is_locked BOOLEAN NOT NULL DEFAULT FALSE,
  replies_count INTEGER NOT NULL DEFAULT 0,
  likes_count INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'visible' CHECK (status IN ('visible', 'pending_review', 'hidden', 'deleted')),
  moderation_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_community_discussions_feed ON public.community_discussions (status, is_pinned DESC, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_community_discussions_content ON public.community_discussions (content_id, content_type, status);

CREATE TABLE IF NOT EXISTS public.community_discussion_replies (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  discussion_id UUID NOT NULL REFERENCES public.community_discussions(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  author_name TEXT NOT NULL DEFAULT 'Viewer',
  parent_reply_id UUID REFERENCES public.community_discussion_replies(id) ON DELETE CASCADE,
  body TEXT NOT NULL,
  contains_spoilers BOOLEAN NOT NULL DEFAULT FALSE,
  likes_count INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'visible' CHECK (status IN ('visible', 'pending_review', 'hidden', 'deleted')),
  moderation_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_community_replies_thread ON public.community_discussion_replies (discussion_id, status, created_at ASC);

-- 6. Community Peer-to-Peer Recommendations ("If you liked X, watch Y")
CREATE TABLE IF NOT EXISTS public.community_recommendations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  author_name TEXT NOT NULL DEFAULT 'Viewer',
  source_content_id INTEGER,
  source_title TEXT,
  recommended_content_id INTEGER NOT NULL,
  recommended_content_type TEXT NOT NULL DEFAULT 'movie' CHECK (recommended_content_type IN ('movie', 'series')),
  recommended_title TEXT NOT NULL,
  recommended_poster TEXT,
  reason TEXT NOT NULL,
  mood_tag TEXT DEFAULT 'must_watch',
  upvotes_count INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'visible' CHECK (status IN ('visible', 'pending_review', 'hidden', 'deleted')),
  moderation_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_community_recs_feed ON public.community_recommendations (status, upvotes_count DESC, created_at DESC);

-- 7. Unified Likes & Emoji Reactions (movies, series, reviews, collections, discussions, recommendations)
CREATE TABLE IF NOT EXISTS public.community_reactions (
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  target_type TEXT NOT NULL CHECK (target_type IN ('movie', 'series', 'review', 'collection', 'discussion', 'reply', 'recommendation')),
  target_id TEXT NOT NULL,
  reaction_type TEXT NOT NULL DEFAULT 'like' CHECK (reaction_type IN ('like', 'love', 'fire', 'mind_blown', 'applause', 'funny', 'upvote')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (user_id, target_type, target_id, reaction_type)
);
CREATE INDEX IF NOT EXISTS idx_community_reactions_target ON public.community_reactions (target_type, target_id);

-- 8. Community Moderation & Abuse Reports Queue
CREATE TABLE IF NOT EXISTS public.community_reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  target_type TEXT NOT NULL CHECK (target_type IN ('collection', 'discussion', 'reply', 'recommendation', 'review', 'comment', 'user')),
  target_id TEXT NOT NULL,
  target_user_id UUID,
  category TEXT NOT NULL CHECK (category IN ('spam', 'harassment', 'hate_speech', 'spoilers', 'explicit', 'impersonation', 'other')),
  details TEXT DEFAULT '',
  auto_flagged BOOLEAN NOT NULL DEFAULT FALSE,
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'reviewing', 'resolved_hidden', 'resolved_removed', 'dismissed')),
  resolved_by UUID,
  resolution_notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  resolved_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_community_reports_status ON public.community_reports (status, created_at DESC);

-- 9. Row-Level Security
ALTER TABLE public.user_follows ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.community_collections ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.community_collection_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.community_discussions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.community_discussion_replies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.community_recommendations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.community_reactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.community_reports ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'community_collections' AND policyname = 'collections_public_read') THEN
    CREATE POLICY collections_public_read ON public.community_collections
      FOR SELECT USING (is_public = TRUE AND status = 'visible' OR auth.uid() = user_id);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'community_discussions' AND policyname = 'discussions_public_read') THEN
    CREATE POLICY discussions_public_read ON public.community_discussions
      FOR SELECT USING (status = 'visible' OR auth.uid() = user_id);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'community_recommendations' AND policyname = 'recs_public_read') THEN
    CREATE POLICY recs_public_read ON public.community_recommendations
      FOR SELECT USING (status = 'visible' OR auth.uid() = user_id);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_follows' AND policyname = 'follows_public_read') THEN
    CREATE POLICY follows_public_read ON public.user_follows FOR SELECT USING (TRUE);
  END IF;
END $$;

-- 10. Seed Starter Featured Public Collections (Idempotent)
INSERT INTO public.community_collections (curator_name, title, description, category, is_public, is_featured, likes_count, items_count)
SELECT v.curator, v.title, v.descr, v.cat, TRUE, TRUE, v.likes, 0
FROM (VALUES
  ('ViesMFlix Editorial', 'Best African Movies', 'Celebrated cinema from Uganda, Nigeria, Kenya, South Africa, and across the continent.', 'african_cinema', 42),
  ('ViesMFlix Editorial', 'Top 20 Psychological Thrillers', 'Mind-bending suspense, unreliable narrators, and unforgettable twists.', 'thriller', 38),
  ('ViesMFlix Editorial', 'Best Historical Movies', 'True stories, empires, and turning points that shaped human history.', 'history', 31),
  ('ViesMFlix Editorial', 'Greatest Football Documentaries', 'Iconic clubs, legendary managers, and unforgettable matches on and off the pitch.', 'sports', 27)
) AS v(curator, title, descr, cat, likes)
WHERE NOT EXISTS (
  SELECT 1 FROM public.community_collections c WHERE LOWER(c.title) = LOWER(v.title)
);

COMMIT;
