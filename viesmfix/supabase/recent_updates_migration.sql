-- ============================================================================
-- ViesMFix: Recent Updates & New Features Migration Script
-- Target Environment: Supabase SQL Editor / PostgreSQL 14+
-- ============================================================================
-- Description:
-- Consolidates all database tables, columns, indexes, and RLS policies introduced
-- in recent updates for:
--  1. User Profile Enhancements & Admin Governance (Suspension, Roles, Avatars)
--  2. User Subscription Tiers & Membership Tracking
--  3. App Usage Telemetry & Watch History Tracking
--  4. Content Catalog Studio & Categories Mapping
--  5. Live Broadcast Studio (Create Stream, Ingest, HLS/RTMP Channels)
--  6. Admin Audit Logging & Security
--  7. Row-Level Security (RLS) & Performance Indexes
-- ============================================================================

-- ── 1. User Profiles Enhancements ───────────────────────────────────────────
-- Ensure all identity, avatar, suspension, and role fields exist on 'profiles'
DO $$ 
BEGIN
  -- Full name & phone
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='profiles' AND column_name='full_name') THEN
    ALTER TABLE profiles ADD COLUMN full_name TEXT;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='profiles' AND column_name='phone_number') THEN
    ALTER TABLE profiles ADD COLUMN phone_number TEXT;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='profiles' AND column_name='country') THEN
    ALTER TABLE profiles ADD COLUMN country TEXT DEFAULT 'Uganda';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='profiles' AND column_name='bio') THEN
    ALTER TABLE profiles ADD COLUMN bio TEXT;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='profiles' AND column_name='avatar_url') THEN
    ALTER TABLE profiles ADD COLUMN avatar_url TEXT;
  END IF;

  -- RBAC Role
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='profiles' AND column_name='role') THEN
    ALTER TABLE profiles ADD COLUMN role TEXT DEFAULT 'user';
  END IF;

  -- Subscription Plan Tag
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='profiles' AND column_name='plan') THEN
    ALTER TABLE profiles ADD COLUMN plan TEXT DEFAULT 'Free';
  END IF;

  -- Account Status ('active', 'suspended', 'banned')
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='profiles' AND column_name='status') THEN
    ALTER TABLE profiles ADD COLUMN status TEXT DEFAULT 'active';
  END IF;

  -- Suspension Controls & Governance
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='profiles' AND column_name='is_suspended') THEN
    ALTER TABLE profiles ADD COLUMN is_suspended BOOLEAN DEFAULT FALSE;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='profiles' AND column_name='suspension_reason') THEN
    ALTER TABLE profiles ADD COLUMN suspension_reason TEXT;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='profiles' AND column_name='last_active') THEN
    ALTER TABLE profiles ADD COLUMN last_active TIMESTAMPTZ DEFAULT NOW();
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_profiles_role   ON profiles(role);
CREATE INDEX IF NOT EXISTS idx_profiles_status ON profiles(status);


-- ── 2. Subscription Tiers & User Subscriptions ───────────────────────────────
CREATE TABLE IF NOT EXISTS subscription_tiers (
  id               BIGSERIAL PRIMARY KEY,
  name             TEXT NOT NULL UNIQUE,
  description      TEXT,
  duration_days    INTEGER NOT NULL DEFAULT 30,
  price            DECIMAL(10,2) NOT NULL DEFAULT 0,
  currency         TEXT NOT NULL DEFAULT 'USD',
  discount_percent DECIMAL(5,2) DEFAULT 0,
  max_screens      INTEGER DEFAULT 1,
  max_quality      TEXT DEFAULT '1080p',
  features         JSONB DEFAULT '[]'::jsonb,
  is_active        BOOLEAN DEFAULT TRUE,
  sort_order       INTEGER DEFAULT 0,
  created_at       TIMESTAMPTZ DEFAULT NOW(),
  updated_at       TIMESTAMPTZ DEFAULT NOW()
);

-- Seed default pricing plans
INSERT INTO subscription_tiers (name, description, duration_days, price, currency, discount_percent, max_screens, max_quality, features, sort_order)
VALUES
  ('Free',        'Ad-supported access to standard catalog', 0,   0.00,  'USD', 0,  1, '480p',  '["Ad-supported","Standard Audio","1 Device"]', 0),
  ('Basic',       'HD streaming on 1 screen',               30,  6.99,  'USD', 0,  1, '720p',  '["Full Catalog","HD Streaming","1 Device","No Ads"]', 1),
  ('Standard',    'Full HD streaming on 2 screens',         30,  11.99, 'USD', 0,  2, '1080p', '["Full Catalog","1080p FHD","2 Screens","Offline Downloads"]', 2),
  ('Premium 4K',  'Ultra HD 4K + HDR + Dolby Atmos',        30,  16.99, 'USD', 10, 4, '4K',    '["Full Catalog","4K HDR","Dolby Atmos","4 Screens","Live Sports"]', 3),
  ('VIP Cinema',  'Unlimited premiere screenings + PPV pass',30, 24.99, 'USD', 20, 5, '4K',    '["VIP Screenings","PPV Pass Included","Priority CDN","Family Sharing"]', 4)
ON CONFLICT (name) DO UPDATE SET
  price = EXCLUDED.price,
  features = EXCLUDED.features;

-- User Subscription Records
CREATE TABLE IF NOT EXISTS user_subscriptions (
  id              BIGSERIAL PRIMARY KEY,
  user_id         UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  tier_id         BIGINT REFERENCES subscription_tiers(id) ON DELETE SET NULL,
  status          TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','cancelled','expired','trial','past_due')),
  starts_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at      TIMESTAMPTZ NOT NULL DEFAULT (NOW() + INTERVAL '30 days'),
  auto_renew      BOOLEAN DEFAULT TRUE,
  payment_method  TEXT DEFAULT 'Mobile Money / Card',
  created_at      TIMESTAMPTZ DEFAULT NOW(),
  updated_at      TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_user_subs_user   ON user_subscriptions(user_id);
CREATE INDEX IF NOT EXISTS idx_user_subs_status ON user_subscriptions(status);


-- ── 3. App Usage & Watch History Telemetry ───────────────────────────────────
CREATE TABLE IF NOT EXISTS watch_history (
  id               BIGSERIAL PRIMARY KEY,
  user_id          UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  movie_id         INTEGER REFERENCES movies(id) ON DELETE CASCADE,
  episode_id       BIGINT,
  progress_seconds INTEGER NOT NULL DEFAULT 0,
  total_seconds    INTEGER NOT NULL DEFAULT 0,
  completed        BOOLEAN DEFAULT FALSE,
  watched_at       TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT chk_content CHECK (movie_id IS NOT NULL OR episode_id IS NOT NULL)
);
CREATE INDEX IF NOT EXISTS idx_watch_user  ON watch_history(user_id);
CREATE INDEX IF NOT EXISTS idx_watch_movie ON watch_history(movie_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_watch_unique_movie
  ON watch_history(user_id, movie_id) WHERE movie_id IS NOT NULL;

-- Ingestion of Device and Telemetry Sessions
CREATE TABLE IF NOT EXISTS analytics_events (
  id            BIGSERIAL PRIMARY KEY,
  user_id       UUID REFERENCES profiles(id) ON DELETE SET NULL,
  event_type    TEXT NOT NULL,
  event_data    JSONB DEFAULT '{}'::jsonb,
  device_info   JSONB DEFAULT '{}'::jsonb,
  ip_address    TEXT,
  created_at    TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_analytics_user ON analytics_events(user_id);
CREATE INDEX IF NOT EXISTS idx_analytics_type ON analytics_events(event_type);
CREATE INDEX IF NOT EXISTS idx_analytics_time ON analytics_events(created_at DESC);


-- ── 4. Content Metadata & Category Junctions ─────────────────────────────────
-- Ensure extended_metadata column exists on movies and tv_series
ALTER TABLE movies ADD COLUMN IF NOT EXISTS extended_metadata JSONB DEFAULT '{}'::jsonb;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'tv_series') THEN
    ALTER TABLE tv_series ADD COLUMN IF NOT EXISTS extended_metadata JSONB DEFAULT '{}'::jsonb;
  END IF;
END $$;

-- Platform Categories
CREATE TABLE IF NOT EXISTS categories (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name        TEXT NOT NULL UNIQUE,
  slug        TEXT NOT NULL UNIQUE,
  description TEXT,
  type        TEXT DEFAULT 'static',
  criteria    JSONB DEFAULT '{}'::jsonb,
  sort_order  INTEGER DEFAULT 0,
  is_active   BOOLEAN DEFAULT true,
  is_featured BOOLEAN DEFAULT false,
  created_at  TIMESTAMPTZ DEFAULT NOW(),
  updated_at  TIMESTAMPTZ DEFAULT NOW()
);

-- Seed basic categories if table is empty
INSERT INTO categories (name, slug, description, sort_order)
VALUES 
  ('Trending Blockbusters', 'trending-blockbusters', 'Most watched titles this week', 1),
  ('Top 10 in East Africa', 'top-10-east-africa', 'Popular local and international picks', 2),
  ('Action & Martial Arts', 'action-martial-arts', 'High adrenaline and explosive blockbusters', 3),
  ('Original Premieres',    'original-premieres',    'Exclusive originals and premieres', 4),
  ('Award-Winning Cinema',  'award-winning',        'Critically acclaimed cinema', 5)
ON CONFLICT (name) DO NOTHING;

-- Junction Table linking Movies/Series to Categories
CREATE TABLE IF NOT EXISTS content_categories (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  category_id  UUID REFERENCES categories(id) ON DELETE CASCADE,
  content_type TEXT NOT NULL DEFAULT 'movie', -- 'movie', 'tv_series'
  content_id   TEXT NOT NULL,                -- Movie/Series ID
  added_at     TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(category_id, content_type, content_id)
);
CREATE INDEX IF NOT EXISTS idx_content_cat_content ON content_categories(content_type, content_id);
CREATE INDEX IF NOT EXISTS idx_content_cat_cat     ON content_categories(category_id);


-- ── 5. Live Broadcast Studio (Live Streams & EPG Schedules) ──────────────────
CREATE TABLE IF NOT EXISTS live_streams (
  id            TEXT PRIMARY KEY,
  title         TEXT NOT NULL,
  description   TEXT,
  thumbnail_url TEXT,
  category      TEXT NOT NULL DEFAULT 'Live Sports',
  start_time    TIMESTAMPTZ DEFAULT NOW(),
  end_time      TIMESTAMPTZ DEFAULT (NOW() + INTERVAL '4 hours'),
  status        TEXT NOT NULL DEFAULT 'scheduled', -- 'live', 'scheduled', 'ended'
  viewer_count  INTEGER NOT NULL DEFAULT 0,
  stream_url    TEXT NOT NULL,
  created_at    TIMESTAMPTZ DEFAULT NOW(),
  updated_at    TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_live_streams_status   ON live_streams(status);
CREATE INDEX IF NOT EXISTS idx_live_streams_category ON live_streams(category);

-- EPG Broadcast Schedules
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


-- ── 6. Admin Audit Logging & Governance ──────────────────────────────────────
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
CREATE INDEX IF NOT EXISTS idx_audit_admin   ON audit_logs(admin_id);
CREATE INDEX IF NOT EXISTS idx_audit_action  ON audit_logs(action_type);
CREATE INDEX IF NOT EXISTS idx_audit_created ON audit_logs(created_at DESC);


-- ── 7. Row-Level Security (RLS) & Client Access Policies ────────────────────
ALTER TABLE live_streams        ENABLE ROW LEVEL SECURITY;
ALTER TABLE live_schedules      ENABLE ROW LEVEL SECURITY;
ALTER TABLE subscription_tiers  ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_subscriptions  ENABLE ROW LEVEL SECURITY;
ALTER TABLE watch_history       ENABLE ROW LEVEL SECURITY;
ALTER TABLE categories          ENABLE ROW LEVEL SECURITY;
ALTER TABLE content_categories  ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_logs          ENABLE ROW LEVEL SECURITY;

-- Public read policies (anyone can view public catalog & live streams)
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE policyname = 'live_streams_public_read') THEN
    CREATE POLICY "live_streams_public_read" ON live_streams FOR SELECT USING (true);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE policyname = 'live_schedules_public_read') THEN
    CREATE POLICY "live_schedules_public_read" ON live_schedules FOR SELECT USING (true);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE policyname = 'tiers_public_read') THEN
    CREATE POLICY "tiers_public_read" ON subscription_tiers FOR SELECT USING (true);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE policyname = 'categories_public_read') THEN
    CREATE POLICY "categories_public_read" ON categories FOR SELECT USING (true);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE policyname = 'content_categories_public_read') THEN
    CREATE POLICY "content_categories_public_read" ON content_categories FOR SELECT USING (true);
  END IF;

  -- User-scoped policies
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE policyname = 'own_subscriptions') THEN
    CREATE POLICY "own_subscriptions" ON user_subscriptions FOR SELECT USING (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE policyname = 'own_watch_history_all') THEN
    CREATE POLICY "own_watch_history_all" ON watch_history FOR ALL USING (auth.uid() = user_id);
  END IF;
END $$;

-- ============================================================================
-- Migration complete. All tables, columns, indexes and policies are active.
-- ============================================================================
