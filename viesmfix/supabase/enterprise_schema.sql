-- ============================================================================
-- ViesMFix Enterprise Schema Extension
-- Adds: media_streams, episodes, live_schedules, subscription_tiers,
--        user_subscriptions, payment_transactions, audit_logs, feature_flags,
--        watch_history, continue_watching, analytics_events
-- Run AFTER the base schema.sql
-- ============================================================================

-- ── Media Streams (links movies/episodes → HLS/DASH manifests) ──────────────
ALTER TABLE movies ADD COLUMN IF NOT EXISTS extended_metadata JSONB DEFAULT '{}'::jsonb;

CREATE TABLE IF NOT EXISTS media_streams (
  id            BIGSERIAL PRIMARY KEY,
  movie_id      INTEGER REFERENCES movies(id) ON DELETE SET NULL,
  episode_id    BIGINT,
  stream_url    TEXT NOT NULL,
  cloudflare_stream_id TEXT,
  drm_key_id    TEXT,
  drm_license_url TEXT,
  quality_levels JSONB DEFAULT '["360p","480p","720p","1080p"]'::jsonb,
  is_premium    BOOLEAN DEFAULT FALSE,
  watermark_enabled BOOLEAN DEFAULT FALSE,
  status        TEXT DEFAULT 'active' CHECK (status IN ('active','processing','error','archived')),
  created_at    TIMESTAMPTZ DEFAULT NOW(),
  updated_at    TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_media_streams_movie ON media_streams(movie_id);

-- ── TV Series / Episodes ────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS tv_series (
  id            BIGSERIAL PRIMARY KEY,
  tmdb_id       INTEGER UNIQUE,
  title         TEXT NOT NULL,
  overview      TEXT,
  poster_path   TEXT,
  backdrop_path TEXT,
  first_air_date DATE,
  vote_average  DECIMAL(3,1),
  genres        JSONB,
  number_of_seasons INTEGER DEFAULT 1,
  is_premium    BOOLEAN DEFAULT FALSE,
  created_at    TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS episodes (
  id            BIGSERIAL PRIMARY KEY,
  series_id     BIGINT NOT NULL REFERENCES tv_series(id) ON DELETE CASCADE,
  season_number INTEGER NOT NULL,
  episode_number INTEGER NOT NULL,
  title         TEXT NOT NULL,
  overview      TEXT,
  still_path    TEXT,
  air_date      DATE,
  runtime_minutes INTEGER,
  stream_id     BIGINT REFERENCES media_streams(id) ON DELETE SET NULL,
  created_at    TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(series_id, season_number, episode_number)
);
CREATE INDEX IF NOT EXISTS idx_episodes_series ON episodes(series_id);

-- ── Live Schedules (EPG) ────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS live_schedules (
  id            BIGSERIAL PRIMARY KEY,
  title         TEXT NOT NULL,
  description   TEXT,
  stream_url    TEXT NOT NULL,
  category      TEXT DEFAULT 'Entertainment',
  poster_url    TEXT,
  start_time    TIMESTAMPTZ,
  end_time      TIMESTAMPTZ,
  is_live       BOOLEAN DEFAULT FALSE,
  viewer_count  INTEGER DEFAULT 0,
  created_at    TIMESTAMPTZ DEFAULT NOW(),
  updated_at    TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_live_schedules_time ON live_schedules(start_time, end_time);
CREATE INDEX IF NOT EXISTS idx_live_schedules_live ON live_schedules(is_live) WHERE is_live = TRUE;

-- ── Live Streams Broadcast Channels ─────────────────────────────────────────
CREATE TABLE IF NOT EXISTS live_streams (
  id            TEXT PRIMARY KEY,
  title         TEXT NOT NULL,
  description   TEXT,
  thumbnail_url TEXT,
  category      TEXT NOT NULL DEFAULT 'Live Sports',
  start_time    TIMESTAMPTZ,
  end_time      TIMESTAMPTZ,
  status        TEXT NOT NULL DEFAULT 'scheduled', -- 'live', 'scheduled', 'ended'
  viewer_count  INTEGER NOT NULL DEFAULT 0,
  stream_url    TEXT NOT NULL,
  created_at    TIMESTAMPTZ DEFAULT NOW(),
  updated_at    TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_live_streams_status ON live_streams(status);
CREATE INDEX IF NOT EXISTS idx_live_streams_category ON live_streams(category);


-- ── Subscription Tiers ──────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS subscription_tiers (
  id              BIGSERIAL PRIMARY KEY,
  name            TEXT NOT NULL UNIQUE,
  description     TEXT,
  duration_days   INTEGER NOT NULL DEFAULT 30,
  price           DECIMAL(10,2) NOT NULL DEFAULT 0,
  currency        TEXT NOT NULL DEFAULT 'USD',
  discount_percent DECIMAL(5,2) DEFAULT 0,
  max_screens     INTEGER DEFAULT 1,
  max_quality     TEXT DEFAULT '1080p',
  features        JSONB DEFAULT '[]'::jsonb,
  is_active       BOOLEAN DEFAULT TRUE,
  sort_order      INTEGER DEFAULT 0,
  created_at      TIMESTAMPTZ DEFAULT NOW(),
  updated_at      TIMESTAMPTZ DEFAULT NOW()
);

-- Seed default tiers
INSERT INTO subscription_tiers (name, description, duration_days, price, currency, discount_percent, max_screens, max_quality, features, sort_order)
VALUES
  ('Free',     'Ad-supported access to selected titles', 0,     0,  'USD', 0,  1, '480p',  '["Limited catalog","Ad-supported","1 device"]', 0),
  ('Basic',    'HD streaming on 1 screen',               30,    5,  'USD', 0,  1, '720p',  '["Full catalog","No ads","HD quality","1 device"]', 1),
  ('Standard', 'Full HD on 2 screens',                   30,   10,  'USD', 10, 2, '1080p', '["Full catalog","No ads","FHD quality","2 devices","Downloads"]', 2),
  ('Premium',  '4K + HDR on 4 screens',                  30,   18,  'USD', 20, 4, '4K',    '["Full catalog","No ads","4K + HDR","4 devices","Downloads","Live sports"]', 3)
ON CONFLICT (name) DO NOTHING;

-- ── User Subscriptions ──────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS user_subscriptions (
  id              BIGSERIAL PRIMARY KEY,
  user_id         UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  tier_id         BIGINT NOT NULL REFERENCES subscription_tiers(id),
  status          TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','cancelled','expired','trial','past_due')),
  starts_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at      TIMESTAMPTZ NOT NULL,
  auto_renew      BOOLEAN DEFAULT TRUE,
  payment_method  TEXT,
  created_at      TIMESTAMPTZ DEFAULT NOW(),
  updated_at      TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_user_subs_user   ON user_subscriptions(user_id);
CREATE INDEX IF NOT EXISTS idx_user_subs_status ON user_subscriptions(status) WHERE status = 'active';

-- ── Payment Transactions ────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS payment_transactions (
  id                BIGSERIAL PRIMARY KEY,
  user_id           UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  subscription_id   BIGINT REFERENCES user_subscriptions(id),
  amount            DECIMAL(10,2) NOT NULL,
  currency          TEXT NOT NULL DEFAULT 'USD',
  provider          TEXT NOT NULL DEFAULT 'stripe' CHECK (provider IN ('stripe','paypal','mobile_money','crypto')),
  provider_tx_id    TEXT,
  status            TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','completed','failed','refunded')),
  created_at        TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_payments_user ON payment_transactions(user_id);

-- ── Audit Logs ──────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS audit_logs (
  id            BIGSERIAL PRIMARY KEY,
  admin_id      UUID REFERENCES profiles(id) ON DELETE SET NULL,
  action_type   TEXT NOT NULL,
  target_table  TEXT NOT NULL,
  target_id     TEXT,
  before_state  JSONB,
  after_state   JSONB,
  ip_address    TEXT,
  user_agent    TEXT,
  created_at    TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_audit_admin     ON audit_logs(admin_id);
CREATE INDEX IF NOT EXISTS idx_audit_action    ON audit_logs(action_type);
CREATE INDEX IF NOT EXISTS idx_audit_created   ON audit_logs(created_at DESC);

-- ── Feature Flags ───────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS feature_flags (
  key         TEXT PRIMARY KEY,
  value       TEXT NOT NULL DEFAULT 'false',
  description TEXT,
  updated_at  TIMESTAMPTZ DEFAULT NOW()
);

INSERT INTO feature_flags (key, value, description) VALUES
  ('enable_subscriptions',              'true',  'Controls paywall enforcement'),
  ('global_subscription_kill_switch',   'false', 'When true, everything is free'),
  ('enable_cloudflare_stream',          'true',  'Route VOD through Cloudflare Stream'),
  ('enable_ai_recommendations',         'true',  'Gemini-powered content recommendations'),
  ('enable_live_chat_websocket',        'true',  'Real-time WebSocket live chat'),
  ('enable_drm_widevine',               'true',  'Widevine DRM enforcement'),
  ('maintenance_mode',                  'false', 'Serve 503 to all users')
ON CONFLICT (key) DO NOTHING;

-- ── Watch History / Continue Watching ────────────────────────────────────────
CREATE TABLE IF NOT EXISTS watch_history (
  id              BIGSERIAL PRIMARY KEY,
  user_id         UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  movie_id        INTEGER REFERENCES movies(id) ON DELETE CASCADE,
  episode_id      BIGINT REFERENCES episodes(id) ON DELETE CASCADE,
  progress_seconds INTEGER NOT NULL DEFAULT 0,
  total_seconds    INTEGER NOT NULL DEFAULT 0,
  completed       BOOLEAN DEFAULT FALSE,
  watched_at      TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT chk_content CHECK (movie_id IS NOT NULL OR episode_id IS NOT NULL)
);
CREATE INDEX IF NOT EXISTS idx_watch_user    ON watch_history(user_id);
CREATE INDEX IF NOT EXISTS idx_watch_movie   ON watch_history(movie_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_watch_unique_movie
  ON watch_history(user_id, movie_id) WHERE movie_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_watch_unique_episode
  ON watch_history(user_id, episode_id) WHERE episode_id IS NOT NULL;

-- ── Analytics Events ────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS analytics_events (
  id            BIGSERIAL PRIMARY KEY,
  user_id       UUID REFERENCES profiles(id) ON DELETE SET NULL,
  event_type    TEXT NOT NULL,
  event_data    JSONB DEFAULT '{}'::jsonb,
  device_info   JSONB DEFAULT '{}'::jsonb,
  ip_address    TEXT,
  created_at    TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_analytics_user  ON analytics_events(user_id);
CREATE INDEX IF NOT EXISTS idx_analytics_type  ON analytics_events(event_type);
CREATE INDEX IF NOT EXISTS idx_analytics_time  ON analytics_events(created_at DESC);

-- ── Add role column to profiles ─────────────────────────────────────────────
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name='profiles' AND column_name='role'
  ) THEN
    ALTER TABLE profiles ADD COLUMN role TEXT;
  END IF;
END$$;

-- ── RLS Policies for new tables ─────────────────────────────────────────────
ALTER TABLE media_streams       ENABLE ROW LEVEL SECURITY;
ALTER TABLE tv_series           ENABLE ROW LEVEL SECURITY;
ALTER TABLE episodes            ENABLE ROW LEVEL SECURITY;
ALTER TABLE live_schedules      ENABLE ROW LEVEL SECURITY;
ALTER TABLE live_streams        ENABLE ROW LEVEL SECURITY;
ALTER TABLE subscription_tiers  ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_subscriptions  ENABLE ROW LEVEL SECURITY;
ALTER TABLE watch_history       ENABLE ROW LEVEL SECURITY;
ALTER TABLE feature_flags       ENABLE ROW LEVEL SECURITY;

-- Replace policies owned by this extension when the script is rerun.
DROP POLICY IF EXISTS "media_streams_public_read" ON media_streams;
DROP POLICY IF EXISTS "tv_series_public_read" ON tv_series;
DROP POLICY IF EXISTS "episodes_public_read" ON episodes;
DROP POLICY IF EXISTS "live_schedules_public_read" ON live_schedules;
DROP POLICY IF EXISTS "live_streams_public_read" ON live_streams;
DROP POLICY IF EXISTS "tiers_public_read" ON subscription_tiers;
DROP POLICY IF EXISTS "flags_public_read" ON feature_flags;
DROP POLICY IF EXISTS "own_subscriptions" ON user_subscriptions;
DROP POLICY IF EXISTS "own_watch_history_select" ON watch_history;
DROP POLICY IF EXISTS "own_watch_history_insert" ON watch_history;
DROP POLICY IF EXISTS "own_watch_history_update" ON watch_history;

-- Public read for catalog tables
CREATE POLICY "media_streams_public_read" ON media_streams FOR SELECT USING (true);
CREATE POLICY "tv_series_public_read"     ON tv_series     FOR SELECT USING (true);
CREATE POLICY "episodes_public_read"      ON episodes      FOR SELECT USING (true);
CREATE POLICY "live_schedules_public_read" ON live_schedules FOR SELECT USING (true);
CREATE POLICY "live_streams_public_read"  ON live_streams  FOR SELECT USING (true);
CREATE POLICY "tiers_public_read"         ON subscription_tiers FOR SELECT USING (true);
CREATE POLICY "flags_public_read"         ON feature_flags FOR SELECT USING (true);

-- User-scoped access for subscriptions and watch history
CREATE POLICY "own_subscriptions"  ON user_subscriptions FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "own_watch_history_select" ON watch_history FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "own_watch_history_insert" ON watch_history FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "own_watch_history_update" ON watch_history FOR UPDATE USING (auth.uid() = user_id);

-- ── Helper Functions ────────────────────────────────────────────────────────
DROP FUNCTION IF EXISTS get_user_active_subscription(UUID);
CREATE OR REPLACE FUNCTION get_user_active_subscription(p_user_id UUID)
RETURNS TABLE (
  tier_name TEXT, max_quality TEXT, max_screens INTEGER,
  expires_at TIMESTAMPTZ, status TEXT
) AS $$
BEGIN
  RETURN QUERY
  SELECT st.name, st.max_quality, st.max_screens, us.expires_at, us.status
  FROM user_subscriptions us
  JOIN subscription_tiers st ON us.tier_id = st.id
  WHERE us.user_id = p_user_id
    AND us.status = 'active'
    AND us.expires_at > NOW()
  ORDER BY us.expires_at DESC
  LIMIT 1;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP FUNCTION IF EXISTS get_continue_watching(UUID, INTEGER);
CREATE OR REPLACE FUNCTION get_continue_watching(p_user_id UUID, p_limit INTEGER DEFAULT 20)
RETURNS TABLE (
  movie_id INTEGER, episode_id BIGINT, progress_seconds INTEGER,
  total_seconds INTEGER, watched_at TIMESTAMPTZ
) AS $$
BEGIN
  RETURN QUERY
  SELECT wh.movie_id, wh.episode_id, wh.progress_seconds,
         wh.total_seconds, wh.watched_at
  FROM watch_history wh
  WHERE wh.user_id = p_user_id
    AND wh.completed = FALSE
    AND wh.progress_seconds > 0
  ORDER BY wh.watched_at DESC
  LIMIT p_limit;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ==========================================
-- USER FEEDBACK / SUPPORT TICKETS
-- ==========================================

CREATE TABLE IF NOT EXISTS public.user_feedback (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL, -- Nullable for guest feedback
    category TEXT NOT NULL CHECK (category IN ('Bug', 'Feature Request', 'General Inquiry', 'Other')),
    subject TEXT NOT NULL,
    message TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'Open' CHECK (status IN ('Open', 'In Progress', 'Resolved')),
    priority TEXT NOT NULL DEFAULT 'Normal' CHECK (priority IN ('Low', 'Normal', 'High', 'Urgent')),
    ai_sentiment TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- RLS Policies for user_feedback
ALTER TABLE public.user_feedback ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Anyone can insert feedback" ON public.user_feedback;
DROP POLICY IF EXISTS "Users can view their own feedback" ON public.user_feedback;

-- Anyone (including guests) can insert feedback
CREATE POLICY "Anyone can insert feedback" 
ON public.user_feedback 
FOR INSERT 
TO public
WITH CHECK (true);

-- Only admins or the creators themselves can view (for now, just the user who created it)
CREATE POLICY "Users can view their own feedback" 
ON public.user_feedback 
FOR SELECT 
TO authenticated 
USING (auth.uid() = user_id);
