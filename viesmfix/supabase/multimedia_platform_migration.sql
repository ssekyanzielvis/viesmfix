-- ============================================================================
-- ViesMFix Multimedia Streaming Platform Expansion Migration (Phase 1)
-- Strictly additive & backward-compatible. Preserves all existing tables.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 1. Unified Content Items (Movies, Documentaries, Animation, Classic TV,
--    Music, Audiobooks, Podcasts, Radio, Digital Books, Education,
--    Historical News, Cultural Archives, Retro Games)
CREATE TABLE IF NOT EXISTS public.content_items (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    external_id TEXT UNIQUE NOT NULL,
    provider TEXT NOT NULL DEFAULT 'internet_archive'
        CHECK (provider IN ('internet_archive', 'tmdb', 'cloudflare', 'internal')),
    tmdb_id INTEGER,
    content_type TEXT NOT NULL
        CHECK (content_type IN (
            'movie', 'documentary', 'animation', 'classic_tv',
            'music', 'audiobook', 'podcast', 'radio',
            'book', 'education', 'historical_news', 'cultural_archive', 'retro_game'
        )),
    title TEXT NOT NULL,
    subtitle TEXT,
    description TEXT,
    creator TEXT,
    narrator TEXT,
    release_year INTEGER,
    original_recording_date TEXT,
    language TEXT DEFAULT 'en',
    country TEXT,
    region TEXT,
    historical_period TEXT,
    subjects JSONB DEFAULT '[]'::jsonb,
    collections JSONB DEFAULT '[]'::jsonb,
    categories JSONB DEFAULT '[]'::jsonb,
    learning_path TEXT,
    thumbnail_url TEXT,
    backdrop_url TEXT,
    primary_stream_url TEXT,
    primary_format TEXT,
    duration_seconds INTEGER DEFAULT 0,
    page_count INTEGER DEFAULT 0,
    age_rating TEXT DEFAULT 'PG',
    is_child_safe BOOLEAN DEFAULT FALSE,
    is_archived_broadcast BOOLEAN DEFAULT FALSE,
    borrowing_restricted BOOLEAN DEFAULT FALSE,
    emulator_supported BOOLEAN DEFAULT FALSE,
    emulator_url TEXT,
    external_archive_url TEXT,
    verification_status TEXT NOT NULL DEFAULT 'pending_verification'
        CHECK (verification_status IN ('pending_verification', 'approved', 'rejected')),
    is_published BOOLEAN DEFAULT FALSE,
    is_featured BOOLEAN DEFAULT FALSE,
    downloads_count INTEGER DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_content_items_type ON public.content_items(content_type);
CREATE INDEX IF NOT EXISTS idx_content_items_published ON public.content_items(is_published, verification_status);
CREATE INDEX IF NOT EXISTS idx_content_items_external_id ON public.content_items(external_id);

-- 2. Content Files (Video Derivatives, Audio Tracks, Audiobook Chapters, Episodes, Book Formats)
CREATE TABLE IF NOT EXISTS public.content_files (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    content_item_id UUID NOT NULL REFERENCES public.content_items(id) ON DELETE CASCADE,
    filename TEXT NOT NULL,
    title TEXT,
    track_number INTEGER DEFAULT 1,
    season_number INTEGER,
    episode_number INTEGER,
    file_format TEXT NOT NULL,
    playback_url TEXT NOT NULL,
    duration_seconds DOUBLE PRECISION DEFAULT 0,
    size_bytes BIGINT DEFAULT 0,
    is_primary BOOLEAN DEFAULT FALSE,
    is_supplementary BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(content_item_id, filename)
);

CREATE INDEX IF NOT EXISTS idx_content_files_item_id ON public.content_files(content_item_id, track_number);

-- 3. Content Rights & Compliance Ledger
CREATE TABLE IF NOT EXISTS public.content_rights (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    content_item_id UUID NOT NULL UNIQUE REFERENCES public.content_items(id) ON DELETE CASCADE,
    source_provider TEXT NOT NULL DEFAULT 'internet_archive',
    source_url TEXT NOT NULL,
    license_url TEXT,
    rights_statement TEXT,
    rights_holder TEXT,
    attribution_required TEXT,
    commercial_use_permitted BOOLEAN DEFAULT FALSE,
    redistribution_permitted BOOLEAN DEFAULT FALSE,
    borrowing_restricted BOOLEAN DEFAULT FALSE,
    territorial_restrictions JSONB DEFAULT '[]'::jsonb,
    verification_status TEXT NOT NULL DEFAULT 'pending_verification'
        CHECK (verification_status IN ('pending_verification', 'approved', 'rejected')),
    verified_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    verified_at TIMESTAMP WITH TIME ZONE,
    review_notes TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 4. Unified Cross-Media Progress (Watching, Listening, Reading)
CREATE TABLE IF NOT EXISTS public.content_progress (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    content_external_id TEXT NOT NULL,
    content_type TEXT NOT NULL,
    title TEXT,
    thumbnail_url TEXT,
    file_filename TEXT,
    track_index INTEGER DEFAULT 0,
    position_seconds INTEGER DEFAULT 0,
    total_seconds INTEGER DEFAULT 0,
    page_number INTEGER DEFAULT 1,
    total_pages INTEGER DEFAULT 1,
    is_completed BOOLEAN DEFAULT FALSE,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(user_id, content_external_id)
);

CREATE INDEX IF NOT EXISTS idx_content_progress_user ON public.content_progress(user_id, updated_at DESC);

-- 5. Unified Personal Library Favorites & Followed Collections
CREATE TABLE IF NOT EXISTS public.content_favorites (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    content_external_id TEXT NOT NULL,
    content_type TEXT NOT NULL,
    title TEXT NOT NULL,
    thumbnail_url TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(user_id, content_external_id)
);

CREATE INDEX IF NOT EXISTS idx_content_favorites_user ON public.content_favorites(user_id, content_type);

-- 6. User Audio & Multimedia Playlists
CREATE TABLE IF NOT EXISTS public.content_playlists (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    description TEXT,
    is_public BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.content_playlist_items (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    playlist_id UUID NOT NULL REFERENCES public.content_playlists(id) ON DELETE CASCADE,
    content_external_id TEXT NOT NULL,
    title TEXT NOT NULL,
    creator TEXT,
    playback_url TEXT NOT NULL,
    thumbnail_url TEXT,
    duration_seconds INTEGER DEFAULT 0,
    sort_order INTEGER DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 7. Controlled Automated Discovery Configuration (Disabled by Default per Part 21.2)
CREATE TABLE IF NOT EXISTS public.discovery_schedules (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    schedule_name TEXT UNIQUE NOT NULL,
    is_enabled BOOLEAN DEFAULT FALSE,
    sync_interval_minutes INTEGER DEFAULT 360,
    target_collections JSONB DEFAULT '["feature_films", "documentary", "animationandcartoons", "classic_tv", "librivoxaudio"]'::jsonb,
    enabled_categories JSONB DEFAULT '["movie", "documentary", "animation", "classic_tv", "audiobook"]'::jsonb,
    batch_size INTEGER DEFAULT 5,
    max_concurrent_requests INTEGER DEFAULT 3,
    retry_limit INTEGER DEFAULT 3,
    last_checkpoint_page INTEGER DEFAULT 1,
    last_run_at TIMESTAMP WITH TIME ZONE,
    last_run_status TEXT DEFAULT 'idle',
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Enable Row-Level Security (RLS)
ALTER TABLE public.content_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.content_files ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.content_rights ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.content_progress ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.content_favorites ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.content_playlists ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.content_playlist_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.discovery_schedules ENABLE ROW LEVEL SECURITY;

-- Public read access ONLY to approved & published content items and their files
DROP POLICY IF EXISTS "Approved published multimedia items are viewable by everyone" ON public.content_items;
CREATE POLICY "Approved published multimedia items are viewable by everyone"
    ON public.content_items FOR SELECT
    USING (is_published = TRUE AND verification_status = 'approved');

DROP POLICY IF EXISTS "Files of published multimedia items are viewable by everyone" ON public.content_files;
CREATE POLICY "Files of published multimedia items are viewable by everyone"
    ON public.content_files FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM public.content_items ci
            WHERE ci.id = content_files.content_item_id
              AND ci.is_published = TRUE
              AND ci.verification_status = 'approved'
        )
    );

-- User-isolated policies for progress, favorites, and playlists
DROP POLICY IF EXISTS "Users manage own content progress" ON public.content_progress;
CREATE POLICY "Users manage own content progress"
    ON public.content_progress FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users manage own content favorites" ON public.content_favorites;
CREATE POLICY "Users manage own content favorites"
    ON public.content_favorites FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users manage own playlists" ON public.content_playlists;
CREATE POLICY "Users manage own playlists"
    ON public.content_playlists FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users manage own playlist items" ON public.content_playlist_items;
CREATE POLICY "Users manage own playlist items"
    ON public.content_playlist_items FOR ALL
    USING (
        EXISTS (
            SELECT 1 FROM public.content_playlists cp
            WHERE cp.id = content_playlist_items.playlist_id
              AND cp.user_id = auth.uid()
        )
    );

-- ============================================================================
-- ROLLBACK STRATEGY (Run only if rolling back Phase 1 expansion tables):
-- DROP TABLE IF EXISTS public.discovery_schedules;
-- DROP TABLE IF EXISTS public.content_playlist_items;
-- DROP TABLE IF EXISTS public.content_playlists;
-- DROP TABLE IF EXISTS public.content_favorites;
-- DROP TABLE IF EXISTS public.content_progress;
-- DROP TABLE IF EXISTS public.content_rights;
-- DROP TABLE IF EXISTS public.content_files;
-- DROP TABLE IF EXISTS public.content_items;
-- ============================================================================
