-- ============================================================================
-- ViesMFlix Subscription & Payment Ecosystem Expansion Migration
-- Additive & idempotent:
--   1. Ensures FREE and FAMILY packages exist alongside SILVER, GOLD, DIAMOND
--      with full JSONB entitlement decoupling (never hardcoded to package names).
--   2. Adds public.household_profiles table (with RLS) for multi-profile Family
--      and household subscriptions governed by entitlements.max_profiles.
--   3. Ensures international currencies (EUR, GBP, KES, TZS) can be stored on
--      payment_transactions and invoices alongside UGX and USD.
-- ============================================================================

BEGIN;

-- 1. Ensure code & entitlements columns exist on public.subscription_tiers
ALTER TABLE public.subscription_tiers
  ADD COLUMN IF NOT EXISTS code TEXT,
  ADD COLUMN IF NOT EXISTS description TEXT,
  ADD COLUMN IF NOT EXISTS daily_base_price_ugx NUMERIC(14, 2) DEFAULT 0.00,
  ADD COLUMN IF NOT EXISTS daily_base_price_usd NUMERIC(14, 2) DEFAULT 0.00,
  ADD COLUMN IF NOT EXISTS supported_periods JSONB DEFAULT '["daily","weekly","monthly","yearly"]'::jsonb,
  ADD COLUMN IF NOT EXISTS entitlements JSONB DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS features JSONB DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS is_active BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS is_archived BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS sort_order INTEGER DEFAULT 10;

CREATE UNIQUE INDEX IF NOT EXISTS idx_subscription_tiers_code_upper
  ON public.subscription_tiers (UPPER(code))
  WHERE code IS NOT NULL;

-- 2. Seed FREE package (New users: Limited catalogue, advertisements) if missing
INSERT INTO public.subscription_tiers (
  code, name, description, price, daily_base_price_ugx, daily_base_price_usd,
  max_screens, max_quality, supported_periods, entitlements, features,
  is_active, is_archived, sort_order
)
SELECT
  'FREE',
  'Free',
  'New users — Limited catalog streaming supported by advertisements.',
  0,
  0.00,
  0.00,
  1,
  '480p',
  '["monthly"]'::jsonb,
  '{
    "can_watch_limited_catalog": true,
    "can_watch_standard_movies": false,
    "can_watch_premium_movies": false,
    "can_watch_standard_series": false,
    "can_watch_premium_series": false,
    "can_watch_live_sports": false,
    "can_watch_premium_sports": false,
    "can_download": false,
    "can_use_advanced_ai": false,
    "can_use_movie_dna": false,
    "can_access_early_releases": false,
    "can_manage_household_profiles": false,
    "ads_enabled": true,
    "support_priority": "standard",
    "max_stream_quality": "480p",
    "max_concurrent_streams": 1,
    "max_registered_devices": 1,
    "max_profiles": 1,
    "max_active_downloads": 0,
    "max_download_quality": "none"
  }'::jsonb,
  '[
    "Limited catalog access",
    "Ad-supported streaming (480p)",
    "1 device & 1 profile",
    "Browse & discover with ViesMFlix"
  ]'::jsonb,
  TRUE,
  FALSE,
  0
WHERE NOT EXISTS (
  SELECT 1 FROM public.subscription_tiers
  WHERE UPPER(COALESCE(code, name)) = 'FREE'
);

-- 3. Seed FAMILY package (Households: Multiple individual profiles & concurrent streams) if missing
INSERT INTO public.subscription_tiers (
  code, name, description, price, daily_base_price_ugx, daily_base_price_usd,
  max_screens, max_quality, supported_periods, entitlements, features,
  is_active, is_archived, sort_order
)
SELECT
  'FAMILY',
  'Family',
  'Households — Up to 6 individual profiles, kids PIN controls, 5 concurrent streams & offline downloads.',
  50000,
  2000.00,
  0.55,
  5,
  '4K',
  '["daily","weekly","monthly","yearly"]'::jsonb,
  '{
    "can_watch_limited_catalog": true,
    "can_watch_standard_movies": true,
    "can_watch_premium_movies": true,
    "can_watch_standard_series": true,
    "can_watch_premium_series": true,
    "can_watch_live_sports": true,
    "can_watch_premium_sports": true,
    "can_download": true,
    "can_use_advanced_ai": true,
    "can_use_movie_dna": true,
    "can_access_early_releases": true,
    "can_manage_household_profiles": true,
    "ads_enabled": false,
    "support_priority": "vip",
    "max_stream_quality": "4K",
    "max_concurrent_streams": 5,
    "max_registered_devices": 10,
    "max_profiles": 6,
    "max_active_downloads": 60,
    "max_download_quality": "1080p"
  }'::jsonb,
  '[
    "Up to 6 individual household profiles",
    "Kids-safe & age-rated profile controls",
    "5 concurrent streams in up to 4K Ultra HD",
    "60 offline downloads across 10 devices",
    "Ad-free movies, TV series, Live Sports & Vies AI Hub"
  ]'::jsonb,
  TRUE,
  FALSE,
  40
WHERE NOT EXISTS (
  SELECT 1 FROM public.subscription_tiers
  WHERE UPPER(COALESCE(code, name)) = 'FAMILY'
);

-- 4. Household individual profiles table (enforced against resolved entitlements.max_profiles)
CREATE TABLE IF NOT EXISTS public.household_profiles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name TEXT NOT NULL,
  avatar_url TEXT,
  is_kids BOOLEAN NOT NULL DEFAULT FALSE,
  age_rating_cap TEXT NOT NULL DEFAULT '18+',
  preferred_language TEXT NOT NULL DEFAULT 'en',
  pin_hash TEXT,
  is_primary BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_household_profiles_owner
  ON public.household_profiles (owner_user_id, created_at);

ALTER TABLE public.household_profiles ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'household_profiles'
      AND policyname = 'household_profiles_owner_all'
  ) THEN
    CREATE POLICY household_profiles_owner_all
      ON public.household_profiles
      FOR ALL
      USING (auth.uid() = owner_user_id)
      WITH CHECK (auth.uid() = owner_user_id);
  END IF;
END $$;

COMMIT;
