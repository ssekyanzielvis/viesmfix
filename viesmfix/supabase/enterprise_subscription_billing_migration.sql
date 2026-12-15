-- ============================================================================
-- ViesMFlix (VMF) Enterprise Subscription, Payment, Billing & Entitlement System
-- Phase 2 Non-Destructive Database Migration
-- ============================================================================

-- 1. Extend public.subscription_tiers with SILVER / GOLD / DIAMOND structured entitlements & daily base prices
ALTER TABLE public.subscription_tiers
  ADD COLUMN IF NOT EXISTS code TEXT UNIQUE,
  ADD COLUMN IF NOT EXISTS daily_base_price_ugx NUMERIC(12,2) NOT NULL DEFAULT 1000.00,
  ADD COLUMN IF NOT EXISTS daily_base_price_usd NUMERIC(12,2) NOT NULL DEFAULT 0.30,
  ADD COLUMN IF NOT EXISTS entitlements JSONB NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS supported_periods JSONB NOT NULL DEFAULT '["daily","weekly","monthly","yearly"]'::jsonb,
  ADD COLUMN IF NOT EXISTS is_archived BOOLEAN NOT NULL DEFAULT FALSE;

-- Backfill code on legacy tiers if null
UPDATE public.subscription_tiers
SET code = UPPER(REGEXP_REPLACE(name, '[^A-Za-z0-9]+', '_', 'g'))
WHERE code IS NULL;

-- Upsert canonical SILVER, GOLD, DIAMOND tiers
INSERT INTO public.subscription_tiers (
  name, code, description, duration_days, price, currency, discount_percent,
  max_screens, max_quality, daily_base_price_ugx, daily_base_price_usd,
  supported_periods, is_active, is_archived, sort_order, features, entitlements
)
VALUES
  (
    'Silver',
    'SILVER',
    'Entry-level package: 720p HD on 1 screen, 2 registered devices, standard movies & series, and selected free sports.',
    1,
    1000.00,
    'UGX',
    0.00,
    1,
    '720p',
    1000.00,
    0.30,
    '["daily","weekly","monthly","yearly"]'::jsonb,
    TRUE,
    FALSE,
    10,
    '["720p HD Playback","1 Concurrent Stream","2 Registered Devices","Standard Movies & Series","Selected Free Sports","Favorites & Watchlists","Standard Customer Support"]'::jsonb,
    '{
      "can_watch_standard_movies": true,
      "can_watch_premium_movies": false,
      "can_watch_standard_series": true,
      "can_watch_premium_series": false,
      "can_watch_live_sports": true,
      "can_watch_premium_sports": false,
      "can_download": false,
      "can_use_advanced_ai": false,
      "can_use_movie_dna": false,
      "can_access_early_releases": false,
      "ads_enabled": true,
      "support_priority": "standard",
      "max_stream_quality": "720p",
      "max_concurrent_streams": 1,
      "max_registered_devices": 2,
      "max_profiles": 1,
      "max_active_downloads": 0,
      "max_download_quality": "none"
    }'::jsonb
  ),
  (
    'Gold',
    'GOLD',
    'Intermediate package: 1080p Full HD on 2 screens, 4 devices, up to 20 offline downloads (720p), premium catalog, and Movie DNA.',
    1,
    2500.00,
    'UGX',
    0.00,
    2,
    '1080p',
    2500.00,
    0.75,
    '["daily","weekly","monthly","yearly"]'::jsonb,
    TRUE,
    FALSE,
    20,
    '["1080p Full HD Playback","2 Concurrent Streams","4 Registered Devices","Up to 20 Offline Downloads (720p)","3 User Profiles","Standard & Premium Movies/Series","Selected Live Sports","Enhanced Movie DNA & AI Recommendations","Priority Customer Support"]'::jsonb,
    '{
      "can_watch_standard_movies": true,
      "can_watch_premium_movies": true,
      "can_watch_standard_series": true,
      "can_watch_premium_series": true,
      "can_watch_live_sports": true,
      "can_watch_premium_sports": false,
      "can_download": true,
      "can_use_advanced_ai": true,
      "can_use_movie_dna": true,
      "can_access_early_releases": false,
      "ads_enabled": false,
      "support_priority": "priority",
      "max_stream_quality": "1080p",
      "max_concurrent_streams": 2,
      "max_registered_devices": 4,
      "max_profiles": 3,
      "max_active_downloads": 20,
      "max_download_quality": "720p"
    }'::jsonb
  ),
  (
    'Diamond',
    'DIAMOND',
    'Ultimate package: 4K UHD on 4 screens, 8 devices, up to 100 offline downloads (up to 4K), full catalog, premium live sports, and early releases.',
    1,
    4500.00,
    'UGX',
    0.00,
    4,
    '4K',
    4500.00,
    1.35,
    '["daily","weekly","monthly","yearly"]'::jsonb,
    TRUE,
    FALSE,
    30,
    '["4K UHD Playback (where supported)","4 Concurrent Streams","8 Registered Devices","Up to 100 Offline Downloads (up to 4K)","5 User Profiles","Full Authorized Movie & Series Catalog","Premium Live Sports","Advanced Movie DNA & Early-Access Content","Highest VIP Support Priority","Ad-Free Experience"]'::jsonb,
    '{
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
      "ads_enabled": false,
      "support_priority": "vip",
      "max_stream_quality": "4K",
      "max_concurrent_streams": 4,
      "max_registered_devices": 8,
      "max_profiles": 5,
      "max_active_downloads": 100,
      "max_download_quality": "4K"
    }'::jsonb
  )
ON CONFLICT (name) DO UPDATE SET
  code = EXCLUDED.code,
  description = EXCLUDED.description,
  daily_base_price_ugx = EXCLUDED.daily_base_price_ugx,
  daily_base_price_usd = EXCLUDED.daily_base_price_usd,
  max_screens = EXCLUDED.max_screens,
  max_quality = EXCLUDED.max_quality,
  supported_periods = EXCLUDED.supported_periods,
  features = EXCLUDED.features,
  entitlements = EXCLUDED.entitlements,
  sort_order = EXCLUDED.sort_order,
  is_active = TRUE,
  updated_at = NOW();

-- 2. Billing Rules & Period Discount Multipliers
CREATE TABLE IF NOT EXISTS public.subscription_billing_rules (
  id INTEGER PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  daily_multiplier NUMERIC(6,4) NOT NULL DEFAULT 1.0000,
  weekly_multiplier NUMERIC(6,4) NOT NULL DEFAULT 0.9500,
  monthly_multiplier NUMERIC(6,4) NOT NULL DEFAULT 0.9300,
  yearly_multiplier NUMERIC(6,4) NOT NULL DEFAULT 0.9000,
  default_daily_price_ugx NUMERIC(12,2) NOT NULL DEFAULT 1000.00,
  base_currency TEXT NOT NULL DEFAULT 'UGX',
  supported_currencies JSONB NOT NULL DEFAULT '["UGX","USD"]'::jsonb,
  usd_to_ugx_rate NUMERIC(12,4) NOT NULL DEFAULT 3700.0000,
  exchange_rate_provider TEXT NOT NULL DEFAULT 'manual_configured',
  conversion_markup_pct NUMERIC(5,2) NOT NULL DEFAULT 0.00,
  ugx_rounding_unit NUMERIC(8,2) NOT NULL DEFAULT 1.00,
  usd_rounding_unit NUMERIC(8,2) NOT NULL DEFAULT 0.01,
  grace_period_days INTEGER NOT NULL DEFAULT 3,
  price_protection_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  proration_mode TEXT NOT NULL DEFAULT 'immediate_credit',
  reminder_days_before JSONB NOT NULL DEFAULT '[7, 3, 1, 0]'::jsonb,
  provider_currency_matrix JSONB NOT NULL DEFAULT '{
    "flutterwave": {
      "mtn_momo": ["UGX"],
      "airtel_money": ["UGX"],
      "visa": ["UGX", "USD"],
      "mastercard": ["UGX", "USD"]
    },
    "pesapal": {
      "mtn_momo": ["UGX"],
      "airtel_money": ["UGX"],
      "visa": ["UGX", "USD"],
      "mastercard": ["UGX", "USD"],
      "pesapal": ["UGX", "USD"]
    }
  }'::jsonb,
  updated_by UUID,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO public.subscription_billing_rules (id)
VALUES (1)
ON CONFLICT (id) DO NOTHING;

-- 3. Explicit Per-Plan / Per-Period / Per-Currency Price Overrides & Price History
CREATE TABLE IF NOT EXISTS public.subscription_prices (
  id BIGSERIAL PRIMARY KEY,
  tier_id BIGINT NOT NULL REFERENCES public.subscription_tiers(id) ON DELETE CASCADE,
  plan_code TEXT NOT NULL,
  billing_period TEXT NOT NULL CHECK (billing_period IN ('daily','weekly','monthly','yearly')),
  currency TEXT NOT NULL CHECK (currency IN ('UGX','USD')),
  override_price NUMERIC(12,2),
  promotional_price NUMERIC(12,2),
  promo_starts_at TIMESTAMPTZ,
  promo_ends_at TIMESTAMPTZ,
  is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  effective_from TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_by UUID,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(tier_id, billing_period, currency)
);

CREATE TABLE IF NOT EXISTS public.subscription_price_history (
  id BIGSERIAL PRIMARY KEY,
  tier_id BIGINT REFERENCES public.subscription_tiers(id) ON DELETE SET NULL,
  plan_code TEXT,
  change_type TEXT NOT NULL,
  previous_values JSONB,
  new_values JSONB NOT NULL,
  effective_from TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  changed_by UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 4. Extend public.user_subscriptions & Lifecycle Events
ALTER TABLE public.user_subscriptions
  DROP CONSTRAINT IF EXISTS user_subscriptions_status_check;

ALTER TABLE public.user_subscriptions
  ADD COLUMN IF NOT EXISTS plan_code TEXT,
  ADD COLUMN IF NOT EXISTS billing_period TEXT NOT NULL DEFAULT 'monthly',
  ADD COLUMN IF NOT EXISTS currency TEXT NOT NULL DEFAULT 'UGX',
  ADD COLUMN IF NOT EXISTS unit_price NUMERIC(12,2) NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS discount_amount NUMERIC(12,2) NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS final_amount NUMERIC(12,2) NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS provider TEXT,
  ADD COLUMN IF NOT EXISTS payment_method_type TEXT,
  ADD COLUMN IF NOT EXISTS provider_plan_id TEXT,
  ADD COLUMN IF NOT EXISTS payment_token_id BIGINT,
  ADD COLUMN IF NOT EXISTS cancel_at_period_end BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS cancelled_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS cancellation_reason TEXT,
  ADD COLUMN IF NOT EXISTS grace_ends_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS paused_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS suspended_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS suspended_by UUID,
  ADD COLUMN IF NOT EXISTS suspension_reason TEXT,
  ADD COLUMN IF NOT EXISTS price_protected_amount NUMERIC(12,2),
  ADD COLUMN IF NOT EXISTS last_reminder_sent_days INTEGER;

ALTER TABLE public.user_subscriptions
  ADD CONSTRAINT user_subscriptions_status_check
  CHECK (status IN (
    'pending_payment','active','trial','grace_period','past_due',
    'paused','cancelled','cancelled_at_period_end','expired','suspended'
  ));

CREATE TABLE IF NOT EXISTS public.subscription_events (
  id BIGSERIAL PRIMARY KEY,
  subscription_id BIGINT REFERENCES public.user_subscriptions(id) ON DELETE CASCADE,
  user_id UUID NOT NULL,
  event_type TEXT NOT NULL,
  from_status TEXT,
  to_status TEXT,
  actor_id UUID,
  actor_type TEXT NOT NULL DEFAULT 'system',
  reason TEXT,
  metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_sub_events_user ON public.subscription_events(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_sub_events_sub ON public.subscription_events(subscription_id, created_at DESC);

-- 5. Extend public.payment_transactions & Create Payment Events, Methods, Invoices, Refunds
ALTER TABLE public.payment_transactions
  DROP CONSTRAINT IF EXISTS payment_transactions_provider_check,
  DROP CONSTRAINT IF EXISTS payment_transactions_status_check;

ALTER TABLE public.payment_transactions
  ADD COLUMN IF NOT EXISTS tx_ref TEXT UNIQUE,
  ADD COLUMN IF NOT EXISTS tier_id BIGINT REFERENCES public.subscription_tiers(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS plan_code TEXT,
  ADD COLUMN IF NOT EXISTS billing_period TEXT DEFAULT 'monthly',
  ADD COLUMN IF NOT EXISTS payment_method_type TEXT,
  ADD COLUMN IF NOT EXISTS display_currency TEXT,
  ADD COLUMN IF NOT EXISTS display_amount NUMERIC(12,2),
  ADD COLUMN IF NOT EXISTS exchange_rate_used NUMERIC(14,6),
  ADD COLUMN IF NOT EXISTS original_amount NUMERIC(12,2),
  ADD COLUMN IF NOT EXISTS discount_amount NUMERIC(12,2) NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS tax_amount NUMERIC(12,2) NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS fee_amount NUMERIC(12,2) NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS promo_code TEXT,
  ADD COLUMN IF NOT EXISTS phone_number_masked TEXT,
  ADD COLUMN IF NOT EXISTS provider_order_tracking_id TEXT,
  ADD COLUMN IF NOT EXISTS checkout_url TEXT,
  ADD COLUMN IF NOT EXISTS provider_response JSONB NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS failure_reason TEXT,
  ADD COLUMN IF NOT EXISTS verified_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS reconciled_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS idempotency_key TEXT UNIQUE,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

ALTER TABLE public.payment_transactions
  ADD CONSTRAINT payment_transactions_provider_check
  CHECK (provider IN ('flutterwave','pesapal','stripe','paypal','mobile_money','crypto','mtn_momo','airtel_money','visa','mastercard','card'));

ALTER TABLE public.payment_transactions
  ADD CONSTRAINT payment_transactions_status_check
  CHECK (status IN ('pending','processing','completed','failed','cancelled','expired','refunded','partially_refunded'));

CREATE INDEX IF NOT EXISTS idx_payment_tx_ref ON public.payment_transactions(tx_ref);
CREATE INDEX IF NOT EXISTS idx_payment_status_created ON public.payment_transactions(status, created_at DESC);

CREATE TABLE IF NOT EXISTS public.payment_provider_events (
  id BIGSERIAL PRIMARY KEY,
  event_id TEXT NOT NULL UNIQUE,
  provider TEXT NOT NULL,
  tx_ref TEXT,
  provider_tx_id TEXT,
  event_type TEXT NOT NULL,
  signature_valid BOOLEAN NOT NULL DEFAULT FALSE,
  processed_status TEXT NOT NULL DEFAULT 'received',
  payload JSONB NOT NULL DEFAULT '{}'::jsonb,
  error_message TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  processed_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_provider_events_tx_ref ON public.payment_provider_events(tx_ref);

CREATE TABLE IF NOT EXISTS public.payment_methods (
  id BIGSERIAL PRIMARY KEY,
  user_id UUID NOT NULL,
  provider TEXT NOT NULL,
  method_type TEXT NOT NULL CHECK (method_type IN ('mtn_momo','airtel_money','visa','mastercard','card','pesapal')),
  label TEXT NOT NULL,
  masked_identifier TEXT NOT NULL,
  provider_token TEXT,
  currency TEXT DEFAULT 'UGX',
  supports_auto_renew BOOLEAN NOT NULL DEFAULT FALSE,
  is_default BOOLEAN NOT NULL DEFAULT FALSE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_payment_methods_user ON public.payment_methods(user_id) WHERE is_active = TRUE;

CREATE TABLE IF NOT EXISTS public.invoices (
  id BIGSERIAL PRIMARY KEY,
  invoice_number TEXT NOT NULL UNIQUE,
  user_id UUID NOT NULL,
  subscription_id BIGINT REFERENCES public.user_subscriptions(id) ON DELETE SET NULL,
  payment_transaction_id BIGINT REFERENCES public.payment_transactions(id) ON DELETE SET NULL,
  plan_code TEXT NOT NULL,
  plan_name TEXT NOT NULL,
  billing_period TEXT NOT NULL,
  currency TEXT NOT NULL,
  subtotal NUMERIC(12,2) NOT NULL,
  discount_amount NUMERIC(12,2) NOT NULL DEFAULT 0,
  tax_amount NUMERIC(12,2) NOT NULL DEFAULT 0,
  fee_amount NUMERIC(12,2) NOT NULL DEFAULT 0,
  total_amount NUMERIC(12,2) NOT NULL,
  payment_method TEXT,
  provider TEXT,
  tx_ref TEXT,
  provider_tx_id TEXT,
  status TEXT NOT NULL DEFAULT 'paid' CHECK (status IN ('draft','open','paid','void','refunded','partially_refunded')),
  line_items JSONB NOT NULL DEFAULT '[]'::jsonb,
  customer_snapshot JSONB NOT NULL DEFAULT '{}'::jsonb,
  issued_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  paid_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_invoices_user ON public.invoices(user_id, issued_at DESC);

CREATE TABLE IF NOT EXISTS public.refunds (
  id BIGSERIAL PRIMARY KEY,
  payment_transaction_id BIGINT NOT NULL REFERENCES public.payment_transactions(id) ON DELETE CASCADE,
  invoice_id BIGINT REFERENCES public.invoices(id) ON DELETE SET NULL,
  user_id UUID NOT NULL,
  amount NUMERIC(12,2) NOT NULL,
  currency TEXT NOT NULL,
  reason TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'requested' CHECK (status IN ('requested','under_review','processing','completed','rejected','failed')),
  provider TEXT NOT NULL,
  provider_refund_id TEXT,
  provider_response JSONB NOT NULL DEFAULT '{}'::jsonb,
  admin_notes TEXT,
  reviewed_by UUID,
  requested_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  processed_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_refunds_user ON public.refunds(user_id, requested_at DESC);
CREATE INDEX IF NOT EXISTS idx_refunds_status ON public.refunds(status);

-- 6. Complimentary Access Grants, Access Groups, and Global Free-Access Policy
CREATE TABLE IF NOT EXISTS public.complimentary_access_grants (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL,
  tier_code TEXT NOT NULL DEFAULT 'DIAMOND',
  grant_type TEXT NOT NULL DEFAULT 'complimentary' CHECK (grant_type IN ('complimentary','trial','promotional','sponsored','override')),
  custom_entitlements JSONB NOT NULL DEFAULT '{}'::jsonb,
  starts_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at TIMESTAMPTZ,
  granted_by UUID,
  reason TEXT NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  revoked_at TIMESTAMPTZ,
  revoked_by UUID,
  revocation_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_comp_grants_user ON public.complimentary_access_grants(user_id) WHERE is_active = TRUE;

CREATE TABLE IF NOT EXISTS public.access_groups (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL UNIQUE,
  slug TEXT NOT NULL UNIQUE,
  description TEXT,
  tier_code TEXT NOT NULL DEFAULT 'GOLD',
  custom_entitlements JSONB NOT NULL DEFAULT '{}'::jsonb,
  starts_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at TIMESTAMPTZ,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_by UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO public.access_groups (name, slug, description, tier_code)
VALUES
  ('Beta Testers', 'beta-testers', 'Early feature testers granted Gold privileges', 'GOLD'),
  ('Staff Members', 'staff-members', 'Internal ViesMFlix team granted Diamond privileges', 'DIAMOND'),
  ('Promotional Users', 'promotional-users', 'Campaign & influencer promotional recipients', 'GOLD'),
  ('Sponsored Users', 'sponsored-users', 'Partner-sponsored viewer accounts', 'SILVER'),
  ('Selected Students', 'selected-students', 'Verified student campus program', 'SILVER'),
  ('Partner Organizations', 'partner-organizations', 'Strategic studio and telecom partners', 'DIAMOND')
ON CONFLICT (slug) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.group_memberships (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES public.access_groups(id) ON DELETE CASCADE,
  user_id UUID NOT NULL,
  added_by UUID,
  reason TEXT,
  expires_at TIMESTAMPTZ,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  revoked_at TIMESTAMPTZ,
  revoked_by UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(group_id, user_id)
);
CREATE INDEX IF NOT EXISTS idx_group_members_user ON public.group_memberships(user_id) WHERE is_active = TRUE;

CREATE TABLE IF NOT EXISTS public.global_access_policies (
  id INTEGER PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  free_access_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  effective_tier_code TEXT NOT NULL DEFAULT 'GOLD',
  allowed_features JSONB NOT NULL DEFAULT '{
    "can_watch_standard_movies": true,
    "can_watch_premium_movies": true,
    "can_watch_standard_series": true,
    "can_watch_premium_series": true,
    "can_watch_live_sports": true,
    "can_watch_premium_sports": false,
    "can_download": false
  }'::jsonb,
  eligible_user_segment TEXT NOT NULL DEFAULT 'all_authenticated' CHECK (eligible_user_segment IN ('everyone','all_authenticated','free_users_only','expired_subscribers')),
  starts_at TIMESTAMPTZ,
  ends_at TIMESTAMPTZ,
  pause_new_billing BOOLEAN NOT NULL DEFAULT FALSE,
  banner_message TEXT DEFAULT 'Free Access Mode is active! Enjoy complimentary streaming.',
  reason TEXT,
  updated_by UUID,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO public.global_access_policies (id)
VALUES (1)
ON CONFLICT (id) DO NOTHING;

-- 7. Promotions, Coupons & Redemptions
CREATE TABLE IF NOT EXISTS public.promotions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  code TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  description TEXT,
  discount_type TEXT NOT NULL CHECK (discount_type IN ('percentage','fixed_amount','free_trial')),
  discount_value NUMERIC(12,2) NOT NULL CHECK (discount_value >= 0),
  currency TEXT CHECK (currency IN ('UGX','USD')),
  trial_days INTEGER DEFAULT 0,
  applicable_plans JSONB NOT NULL DEFAULT '["SILVER","GOLD","DIAMOND"]'::jsonb,
  applicable_periods JSONB NOT NULL DEFAULT '["daily","weekly","monthly","yearly"]'::jsonb,
  first_time_only BOOLEAN NOT NULL DEFAULT FALSE,
  max_redemptions INTEGER,
  max_per_user INTEGER NOT NULL DEFAULT 1,
  current_redemptions INTEGER NOT NULL DEFAULT 0,
  starts_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at TIMESTAMPTZ,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_by UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO public.promotions (code, name, description, discount_type, discount_value, first_time_only)
VALUES
  ('WELCOME10', 'Welcome 10% Off', '10% discount on any Silver, Gold, or Diamond plan', 'percentage', 10.00, TRUE),
  ('SAVE10', 'Save 10%', '10% promotional discount', 'percentage', 10.00, FALSE),
  ('PROMO25', '25% Launch Offer', '25% discount on monthly and yearly plans', 'percentage', 25.00, FALSE)
ON CONFLICT (code) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.promotion_redemptions (
  id BIGSERIAL PRIMARY KEY,
  promotion_id UUID NOT NULL REFERENCES public.promotions(id) ON DELETE CASCADE,
  code TEXT NOT NULL,
  user_id UUID NOT NULL,
  subscription_id BIGINT REFERENCES public.user_subscriptions(id) ON DELETE SET NULL,
  payment_transaction_id BIGINT REFERENCES public.payment_transactions(id) ON DELETE SET NULL,
  discount_applied NUMERIC(12,2) NOT NULL,
  currency TEXT NOT NULL,
  redeemed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_promo_redemptions_user ON public.promotion_redemptions(user_id, code);

-- 8. Device Registration, Concurrent Playback Leases & Offline Download Entitlements
CREATE TABLE IF NOT EXISTS public.registered_devices (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL,
  device_key TEXT NOT NULL,
  device_name TEXT NOT NULL,
  device_type TEXT NOT NULL DEFAULT 'mobile' CHECK (device_type IN ('mobile','tablet','tv','web','desktop')),
  platform TEXT NOT NULL DEFAULT 'Android',
  app_version TEXT,
  last_ip TEXT,
  is_revoked BOOLEAN NOT NULL DEFAULT FALSE,
  registered_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  last_active_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(user_id, device_key)
);
CREATE INDEX IF NOT EXISTS idx_reg_devices_user ON public.registered_devices(user_id) WHERE is_revoked = FALSE;

CREATE TABLE IF NOT EXISTS public.playback_sessions (
  session_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL,
  device_id UUID REFERENCES public.registered_devices(id) ON DELETE CASCADE,
  device_key TEXT,
  content_type TEXT NOT NULL DEFAULT 'movie',
  content_id TEXT NOT NULL,
  granted_quality TEXT NOT NULL DEFAULT '720p',
  started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  last_heartbeat_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at TIMESTAMPTZ NOT NULL DEFAULT (NOW() + INTERVAL '2 minutes'),
  is_active BOOLEAN NOT NULL DEFAULT TRUE
);
CREATE INDEX IF NOT EXISTS idx_playback_sessions_active ON public.playback_sessions(user_id, is_active, expires_at);

CREATE TABLE IF NOT EXISTS public.download_records (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL,
  device_id UUID REFERENCES public.registered_devices(id) ON DELETE SET NULL,
  device_key TEXT,
  content_type TEXT NOT NULL DEFAULT 'movie',
  content_id INTEGER NOT NULL,
  title TEXT,
  quality TEXT NOT NULL DEFAULT '720p',
  status TEXT NOT NULL DEFAULT 'authorized' CHECK (status IN ('authorized','downloading','paused','completed','expired','deleted','revoked')),
  progress_percent INTEGER NOT NULL DEFAULT 0,
  size_mb INTEGER NOT NULL DEFAULT 800,
  license_token TEXT NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL DEFAULT (NOW() + INTERVAL '30 days'),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_download_records_user ON public.download_records(user_id, status);

-- 9. Content Access Classification & Pay-Per-View (PPV)
ALTER TABLE public.movies
  ADD COLUMN IF NOT EXISTS access_tier TEXT NOT NULL DEFAULT 'silver';

ALTER TABLE public.tv_series
  ADD COLUMN IF NOT EXISTS access_tier TEXT NOT NULL DEFAULT 'silver';

ALTER TABLE public.episodes
  ADD COLUMN IF NOT EXISTS access_tier TEXT;

ALTER TABLE public.live_streams
  ADD COLUMN IF NOT EXISTS access_tier TEXT NOT NULL DEFAULT 'silver',
  ADD COLUMN IF NOT EXISTS ppv_price_ugx NUMERIC(12,2),
  ADD COLUMN IF NOT EXISTS ppv_price_usd NUMERIC(12,2);

CREATE TABLE IF NOT EXISTS public.pay_per_view_events (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  content_type TEXT NOT NULL CHECK (content_type IN ('movie','tv_series','episode','live_stream','sport_event')),
  content_id TEXT NOT NULL,
  title TEXT NOT NULL,
  price_ugx NUMERIC(12,2) NOT NULL DEFAULT 10000.00,
  price_usd NUMERIC(12,2) NOT NULL DEFAULT 3.00,
  included_in_diamond BOOLEAN NOT NULL DEFAULT FALSE,
  diamond_discount_pct NUMERIC(5,2) NOT NULL DEFAULT 20.00,
  gold_discount_pct NUMERIC(5,2) NOT NULL DEFAULT 10.00,
  purchase_starts_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  purchase_ends_at TIMESTAMPTZ,
  viewing_window_hours INTEGER NOT NULL DEFAULT 48,
  replay_available BOOLEAN NOT NULL DEFAULT TRUE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(content_type, content_id)
);

CREATE TABLE IF NOT EXISTS public.pay_per_view_purchases (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ppv_event_id UUID NOT NULL REFERENCES public.pay_per_view_events(id) ON DELETE CASCADE,
  user_id UUID NOT NULL,
  payment_transaction_id BIGINT REFERENCES public.payment_transactions(id) ON DELETE SET NULL,
  amount_paid NUMERIC(12,2) NOT NULL,
  currency TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('pending','active','expired','refunded')),
  purchased_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at TIMESTAMPTZ NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_ppv_purchases_user ON public.pay_per_view_purchases(user_id, status);
