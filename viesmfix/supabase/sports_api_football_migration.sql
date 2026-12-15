-- ============================================================================
-- ViesMFlix (VMF) — Enterprise Live Sports & API-Football V3 Migration
-- Additive, non-destructive, idempotent PostgreSQL schema migration.
-- Supports: Quota management, request logs, competitions & priorities, teams,
-- venues, normalized fixtures, standings, authorized live broadcasts,
-- user preferences, match reminders, and persistent L2 response cache.
-- ============================================================================

-- 1. Provider & Quota Configuration (Singleton config row id = 1)
CREATE TABLE IF NOT EXISTS public.sports_provider_config (
    id INTEGER PRIMARY KEY DEFAULT 1 CHECK (id = 1),
    provider_name TEXT NOT NULL DEFAULT 'api_football',
    api_host TEXT NOT NULL DEFAULT 'https://v3.football.api-sports.io',
    sync_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    daily_budget_limit INTEGER NOT NULL DEFAULT 100,
    reserved_admin_quota INTEGER NOT NULL DEFAULT 10,
    low_quota_threshold INTEGER NOT NULL DEFAULT 35,
    critical_quota_threshold INTEGER NOT NULL DEFAULT 15,
    rate_limit_per_minute INTEGER NOT NULL DEFAULT 10,
    live_poll_interval_seconds INTEGER NOT NULL DEFAULT 360,
    idle_poll_interval_seconds INTEGER NOT NULL DEFAULT 3600,
    cache_ttls_json JSONB NOT NULL DEFAULT '{
        "status": 300,
        "timezone": 2592000,
        "countries": 2592000,
        "leagues": 604800,
        "teams": 604800,
        "teams_statistics": 86400,
        "teams_seasons": 604800,
        "venues": 2592000,
        "standings": 43200,
        "fixtures_live": 240,
        "fixtures_date": 21600,
        "fixtures_detail": 300,
        "fixtures_h2h": 86400,
        "fixtures_statistics": 300,
        "fixtures_events": 240,
        "fixtures_lineups": 900,
        "fixtures_players": 600,
        "players": 172800,
        "players_squads": 172800,
        "topscorers": 43200,
        "topassists": 43200,
        "topyellowcards": 43200,
        "topredcards": 43200,
        "injuries": 43200,
        "predictions": 43200,
        "transfers": 172800,
        "coachs": 172800,
        "trophies": 604800
    }'::jsonb,
    feature_flags_json JSONB NOT NULL DEFAULT '{
        "enable_live_polling": true,
        "enable_on_demand_stats": true,
        "enable_predictions": true,
        "enable_lineups": true,
        "enable_standings": true,
        "enable_player_stats": true,
        "enable_notifications": true
    }'::jsonb,
    unsupported_features_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    last_status_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    last_sync_at TIMESTAMPTZ,
    next_sync_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO public.sports_provider_config (id)
VALUES (1)
ON CONFLICT (id) DO NOTHING;

-- 2. Daily Quota Ledger (Atomic tracking per UTC day)
CREATE TABLE IF NOT EXISTS public.sports_quota_daily (
    usage_date DATE PRIMARY KEY DEFAULT (CURRENT_TIMESTAMP AT TIME ZONE 'UTC')::date,
    daily_limit INTEGER NOT NULL DEFAULT 100,
    requests_consumed INTEGER NOT NULL DEFAULT 0,
    provider_reported_consumed INTEGER NOT NULL DEFAULT 0,
    reserved_quota INTEGER NOT NULL DEFAULT 10,
    rate_limit_per_minute INTEGER NOT NULL DEFAULT 10,
    rate_limit_remaining_minute INTEGER NOT NULL DEFAULT 10,
    failed_requests INTEGER NOT NULL DEFAULT 0,
    cached_hits INTEGER NOT NULL DEFAULT 0,
    coalesced_hits INTEGER NOT NULL DEFAULT 0,
    by_endpoint JSONB NOT NULL DEFAULT '{}'::jsonb,
    by_source JSONB NOT NULL DEFAULT '{}'::jsonb,
    quota_reset_at TIMESTAMPTZ NOT NULL DEFAULT ((CURRENT_TIMESTAMP AT TIME ZONE 'UTC')::date + INTERVAL '1 day'),
    last_request_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 3. API Request & Sync Audit Logs
CREATE TABLE IF NOT EXISTS public.sports_api_request_logs (
    id BIGSERIAL PRIMARY KEY,
    endpoint TEXT NOT NULL,
    params_hash TEXT NOT NULL,
    query_params JSONB NOT NULL DEFAULT '{}'::jsonb,
    source TEXT NOT NULL DEFAULT 'api',
    cache_hit BOOLEAN NOT NULL DEFAULT FALSE,
    coalesced BOOLEAN NOT NULL DEFAULT FALSE,
    http_status INTEGER,
    latency_ms INTEGER,
    quota_remaining INTEGER,
    error_message TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_sports_req_logs_created ON public.sports_api_request_logs(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_sports_req_logs_endpoint ON public.sports_api_request_logs(endpoint, created_at DESC);

-- 4. Football Competitions (Leagues & Cups) with Admin Priority
CREATE TABLE IF NOT EXISTS public.sports_competitions (
    league_id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    type TEXT NOT NULL DEFAULT 'League',
    country_name TEXT,
    country_code TEXT,
    country_flag TEXT,
    logo_url TEXT,
    current_season INTEGER NOT NULL DEFAULT 2024,
    seasons_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    coverage_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    priority TEXT NOT NULL DEFAULT 'normal'
        CHECK (priority IN ('critical', 'high', 'normal', 'low', 'disabled')),
    is_featured BOOLEAN NOT NULL DEFAULT FALSE,
    sort_order INTEGER NOT NULL DEFAULT 100,
    synced_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_sports_competitions_priority ON public.sports_competitions(priority, sort_order ASC);

-- Seed ViesMFlix Audience Priority Competitions
INSERT INTO public.sports_competitions (league_id, name, type, country_name, country_code, logo_url, current_season, priority, is_featured, sort_order)
VALUES
    (39,  'Premier League',              'League', 'England',      'GB', 'https://media.api-sports.io/football/leagues/39.png',  2024, 'critical', TRUE,  1),
    (2,   'UEFA Champions League',       'Cup',    'World',        'EU', 'https://media.api-sports.io/football/leagues/2.png',   2024, 'critical', TRUE,  2),
    (140, 'La Liga',                     'League', 'Spain',        'ES', 'https://media.api-sports.io/football/leagues/140.png', 2024, 'critical', TRUE,  3),
    (585, 'Uganda Premier League',       'League', 'Uganda',       'UG', 'https://media.api-sports.io/football/leagues/585.png', 2024, 'critical', TRUE,  4),
    (6,   'Africa Cup of Nations',       'Cup',    'World',        'AF', 'https://media.api-sports.io/football/leagues/6.png',   2024, 'critical', TRUE,  5),
    (12,  'CAF Champions League',        'Cup',    'World',        'AF', 'https://media.api-sports.io/football/leagues/12.png',  2024, 'high',     TRUE,  6),
    (3,   'UEFA Europa League',          'Cup',    'World',        'EU', 'https://media.api-sports.io/football/leagues/3.png',   2024, 'high',     TRUE,  7),
    (135, 'Serie A',                     'League', 'Italy',        'IT', 'https://media.api-sports.io/football/leagues/135.png', 2024, 'high',     TRUE,  8),
    (78,  'Bundesliga',                  'League', 'Germany',      'DE', 'https://media.api-sports.io/football/leagues/78.png',  2024, 'high',     TRUE,  9),
    (61,  'Ligue 1',                     'League', 'France',       'FR', 'https://media.api-sports.io/football/leagues/61.png',  2024, 'high',     FALSE, 10),
    (848, 'UEFA Europa Conference League','Cup',   'World',        'EU', 'https://media.api-sports.io/football/leagues/848.png', 2024, 'normal',   FALSE, 11),
    (20,  'CAF Confederation Cup',       'Cup',    'World',        'AF', 'https://media.api-sports.io/football/leagues/20.png',  2024, 'normal',   FALSE, 12),
    (1,   'FIFA World Cup',              'Cup',    'World',        'WO', 'https://media.api-sports.io/football/leagues/1.png',   2026, 'critical', TRUE,  13),
    (45,  'FA Cup',                      'Cup',    'England',      'GB', 'https://media.api-sports.io/football/leagues/45.png',  2024, 'normal',   FALSE, 14)
ON CONFLICT (league_id) DO NOTHING;

-- 5. Venues (Stadiums)
CREATE TABLE IF NOT EXISTS public.sports_venues (
    venue_id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    address TEXT,
    city TEXT,
    country TEXT,
    capacity INTEGER,
    surface TEXT,
    image_url TEXT,
    synced_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 6. Teams
CREATE TABLE IF NOT EXISTS public.sports_teams (
    team_id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    code TEXT,
    country TEXT,
    founded INTEGER,
    national BOOLEAN NOT NULL DEFAULT FALSE,
    logo_url TEXT,
    venue_id INTEGER,
    venue_name TEXT,
    venue_city TEXT,
    venue_capacity INTEGER,
    squad_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    statistics_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    coaches_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    synced_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_sports_teams_name ON public.sports_teams(name);

-- 7. Normalized Fixtures & Match Centre Repository
CREATE TABLE IF NOT EXISTS public.sports_fixtures (
    fixture_id BIGINT PRIMARY KEY,
    league_id INTEGER,
    league_name TEXT NOT NULL,
    league_country TEXT,
    league_logo TEXT,
    season INTEGER,
    round TEXT,
    home_team_id INTEGER,
    home_team_name TEXT NOT NULL,
    home_team_logo TEXT,
    home_team_winner BOOLEAN,
    away_team_id INTEGER,
    away_team_name TEXT NOT NULL,
    away_team_logo TEXT,
    away_team_winner BOOLEAN,
    kickoff_at TIMESTAMPTZ NOT NULL,
    timezone TEXT NOT NULL DEFAULT 'UTC',
    venue_id INTEGER,
    venue_name TEXT,
    venue_city TEXT,
    referee TEXT,
    status_short TEXT NOT NULL DEFAULT 'NS',
    status_long TEXT NOT NULL DEFAULT 'Not Started',
    status_category TEXT NOT NULL DEFAULT 'upcoming'
        CHECK (status_category IN ('live', 'upcoming', 'finished', 'postponed', 'cancelled')),
    elapsed_minutes INTEGER,
    extra_minutes INTEGER,
    home_goals INTEGER,
    away_goals INTEGER,
    halftime_home INTEGER,
    halftime_away INTEGER,
    fulltime_home INTEGER,
    fulltime_away INTEGER,
    extratime_home INTEGER,
    extratime_away INTEGER,
    penalty_home INTEGER,
    penalty_away INTEGER,
    events_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    statistics_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    lineups_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    players_stats_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    h2h_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    predictions_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    injuries_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    is_featured BOOLEAN NOT NULL DEFAULT FALSE,
    source_timestamp BIGINT,
    synced_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_sports_fixtures_kickoff ON public.sports_fixtures(kickoff_at DESC);
CREATE INDEX IF NOT EXISTS idx_sports_fixtures_status ON public.sports_fixtures(status_category, kickoff_at ASC);
CREATE INDEX IF NOT EXISTS idx_sports_fixtures_league ON public.sports_fixtures(league_id, kickoff_at DESC);
CREATE INDEX IF NOT EXISTS idx_sports_fixtures_teams ON public.sports_fixtures(home_team_id, away_team_id);

-- 8. Competition Standings & Leaderboards
CREATE TABLE IF NOT EXISTS public.sports_standings (
    league_id INTEGER NOT NULL,
    season INTEGER NOT NULL,
    league_name TEXT,
    league_logo TEXT,
    country_name TEXT,
    standings_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    top_scorers_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    top_assists_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    top_yellow_cards_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    top_red_cards_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    synced_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (league_id, season)
);

-- 9. Authorized Live Sports Video Broadcasts (Separates API-Football Data from Video Streams)
CREATE TABLE IF NOT EXISTS public.sports_live_broadcasts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    fixture_id BIGINT NOT NULL REFERENCES public.sports_fixtures(fixture_id) ON DELETE CASCADE,
    live_stream_id TEXT,
    title TEXT NOT NULL,
    stream_url TEXT NOT NULL,
    cloudflare_stream_id TEXT,
    highlight_url TEXT,
    access_tier TEXT NOT NULL DEFAULT 'free'
        CHECK (access_tier IN ('free', 'silver', 'gold', 'diamond', 'ppv')),
    ppv_price NUMERIC(12,2),
    ppv_currency TEXT NOT NULL DEFAULT 'UGX',
    is_verified_playable BOOLEAN NOT NULL DEFAULT TRUE,
    drm_protected BOOLEAN NOT NULL DEFAULT FALSE,
    rights_territories JSONB NOT NULL DEFAULT '["ALL"]'::jsonb,
    status TEXT NOT NULL DEFAULT 'live'
        CHECK (status IN ('scheduled', 'live', 'ended', 'disabled')),
    created_by UUID,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(fixture_id)
);
CREATE INDEX IF NOT EXISTS idx_sports_broadcasts_fixture ON public.sports_live_broadcasts(fixture_id);

-- 10. User Sports Preferences (Favorite Teams, Followed Competitions, Notification Settings)
CREATE TABLE IF NOT EXISTS public.sports_user_preferences (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    favorite_team_ids JSONB NOT NULL DEFAULT '[]'::jsonb,
    favorite_teams_meta JSONB NOT NULL DEFAULT '[]'::jsonb,
    followed_league_ids JSONB NOT NULL DEFAULT '[39, 2, 140, 585, 6]'::jsonb,
    notify_kickoff BOOLEAN NOT NULL DEFAULT TRUE,
    notify_goals BOOLEAN NOT NULL DEFAULT TRUE,
    notify_red_cards BOOLEAN NOT NULL DEFAULT TRUE,
    notify_halftime BOOLEAN NOT NULL DEFAULT FALSE,
    notify_fulltime BOOLEAN NOT NULL DEFAULT TRUE,
    notify_postponements BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 11. Match Reminders & Deduplicated Event Notification Ledger
CREATE TABLE IF NOT EXISTS public.sports_match_reminders (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    fixture_id BIGINT NOT NULL,
    match_title TEXT,
    kickoff_at TIMESTAMPTZ,
    remind_minutes_before INTEGER NOT NULL DEFAULT 15,
    is_sent BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(user_id, fixture_id)
);
CREATE INDEX IF NOT EXISTS idx_sports_reminders_user ON public.sports_match_reminders(user_id);

CREATE TABLE IF NOT EXISTS public.sports_notification_events_sent (
    event_dedup_key TEXT PRIMARY KEY,
    fixture_id BIGINT NOT NULL,
    event_type TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 12. Persistent L2 Response Cache (Survives backend restarts; prevents duplicate quota usage)
CREATE TABLE IF NOT EXISTS public.sports_cache_entries (
    cache_key TEXT PRIMARY KEY,
    endpoint TEXT NOT NULL,
    query_params JSONB NOT NULL DEFAULT '{}'::jsonb,
    payload_json JSONB NOT NULL,
    item_count INTEGER NOT NULL DEFAULT 0,
    fetched_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_sports_cache_endpoint ON public.sports_cache_entries(endpoint, expires_at DESC);

-- Row-Level Security Policies
ALTER TABLE public.sports_provider_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sports_quota_daily ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sports_api_request_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sports_competitions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sports_venues ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sports_teams ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sports_fixtures ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sports_standings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sports_live_broadcasts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sports_user_preferences ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sports_match_reminders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sports_cache_entries ENABLE ROW LEVEL SECURITY;

-- Public read access for non-sensitive sports catalog tables (enables safe mobile read fallback without exposing API key)
DROP POLICY IF EXISTS "Public read sports_competitions" ON public.sports_competitions;
CREATE POLICY "Public read sports_competitions" ON public.sports_competitions FOR SELECT USING (true);

DROP POLICY IF EXISTS "Public read sports_venues" ON public.sports_venues;
CREATE POLICY "Public read sports_venues" ON public.sports_venues FOR SELECT USING (true);

DROP POLICY IF EXISTS "Public read sports_teams" ON public.sports_teams;
CREATE POLICY "Public read sports_teams" ON public.sports_teams FOR SELECT USING (true);

DROP POLICY IF EXISTS "Public read sports_fixtures" ON public.sports_fixtures;
CREATE POLICY "Public read sports_fixtures" ON public.sports_fixtures FOR SELECT USING (true);

DROP POLICY IF EXISTS "Public read sports_standings" ON public.sports_standings;
CREATE POLICY "Public read sports_standings" ON public.sports_standings FOR SELECT USING (true);

DROP POLICY IF EXISTS "Public read sports_live_broadcasts" ON public.sports_live_broadcasts;
CREATE POLICY "Public read sports_live_broadcasts" ON public.sports_live_broadcasts FOR SELECT USING (true);

-- User-isolated policies for preferences and reminders
DROP POLICY IF EXISTS "Users manage own sports_user_preferences" ON public.sports_user_preferences;
CREATE POLICY "Users manage own sports_user_preferences"
    ON public.sports_user_preferences FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users manage own sports_match_reminders" ON public.sports_match_reminders;
CREATE POLICY "Users manage own sports_match_reminders"
    ON public.sports_match_reminders FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);
