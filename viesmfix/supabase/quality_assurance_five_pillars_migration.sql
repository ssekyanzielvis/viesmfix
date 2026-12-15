-- =============================================================================
-- ViesMFlix Five-Pillar Quality Assurance & Security Hardening Migration
-- Safe, idempotent migration (non-destructive; safe to run multiple times)
-- Covers:
--   1. Subscription schema alignment (ends_at, payment_ref, expires_at nullable)
--   2. Archiving legacy subscription tiers so Silver / Gold / Diamond stay clean
--   3. Strict Row-Level Security (RLS) on all billing, payment & download tables
--   4. Reviews, Comments (DELETE policy + comment_reactions unique index) & Watchlist alignment
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 1. Align public.user_subscriptions columns used by checkout & entitlements
-- -----------------------------------------------------------------------------
ALTER TABLE IF EXISTS public.user_subscriptions
  ADD COLUMN IF NOT EXISTS ends_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS payment_ref TEXT;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'user_subscriptions'
      AND column_name = 'expires_at'
  ) THEN
    EXECUTE 'ALTER TABLE public.user_subscriptions ALTER COLUMN expires_at DROP NOT NULL';
    EXECUTE 'UPDATE public.user_subscriptions SET ends_at = expires_at WHERE ends_at IS NULL AND expires_at IS NOT NULL';
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_user_subscriptions_user_status_ends
  ON public.user_subscriptions (user_id, status, ends_at DESC);

-- -----------------------------------------------------------------------------
-- 2. Archive legacy pre-Silver/Gold/Diamond tiers so plans UI is uncluttered
-- -----------------------------------------------------------------------------
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'subscription_tiers'
  ) THEN
    UPDATE public.subscription_tiers
    SET is_active = FALSE
    WHERE UPPER(COALESCE(code, name, '')) NOT IN ('SILVER', 'GOLD', 'DIAMOND')
      AND LOWER(COALESCE(name, '')) IN ('free', 'basic', 'standard', 'premium', 'premium 4k', 'vip cinema');
  END IF;
END $$;

-- -----------------------------------------------------------------------------
-- 3. Strict Row-Level Security (RLS) on billing, payment & device tables
-- -----------------------------------------------------------------------------
DO $$
DECLARE
  tbl TEXT;
  user_owned_tables TEXT[] := ARRAY[
    'payment_transactions',
    'payment_methods',
    'invoices',
    'refunds',
    'subscription_events',
    'complimentary_access_grants',
    'registered_devices',
    'playback_sessions',
    'download_records',
    'promotion_redemptions',
    'pay_per_view_purchases'
  ];
  public_read_tables TEXT[] := ARRAY[
    'subscription_billing_rules',
    'subscription_prices',
    'promotions',
    'global_access_policies',
    'pay_per_view_events'
  ];
  admin_only_tables TEXT[] := ARRAY[
    'payment_provider_events',
    'subscription_price_history',
    'access_groups',
    'group_memberships'
  ];
BEGIN
  FOREACH tbl IN ARRAY user_owned_tables LOOP
    IF EXISTS (
      SELECT 1 FROM information_schema.tables
      WHERE table_schema = 'public' AND table_name = tbl
    ) THEN
      EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', tbl);
      IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE schemaname = 'public' AND tablename = tbl AND policyname = tbl || '_owner_select'
      ) THEN
        EXECUTE format(
          'CREATE POLICY %I ON public.%I FOR SELECT USING (auth.uid() = user_id)',
          tbl || '_owner_select', tbl
        );
      END IF;
    END IF;
  END LOOP;

  FOREACH tbl IN ARRAY public_read_tables LOOP
    IF EXISTS (
      SELECT 1 FROM information_schema.tables
      WHERE table_schema = 'public' AND table_name = tbl
    ) THEN
      EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', tbl);
      IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE schemaname = 'public' AND tablename = tbl AND policyname = tbl || '_public_select'
      ) THEN
        EXECUTE format(
          'CREATE POLICY %I ON public.%I FOR SELECT USING (TRUE)',
          tbl || '_public_select', tbl
        );
      END IF;
    END IF;
  END LOOP;

  FOREACH tbl IN ARRAY admin_only_tables LOOP
    IF EXISTS (
      SELECT 1 FROM information_schema.tables
      WHERE table_schema = 'public' AND table_name = tbl
    ) THEN
      EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', tbl);
    END IF;
  END LOOP;
END $$;

-- -----------------------------------------------------------------------------
-- 4. Reviews, Comments, Reactions & Watchlist schema + RLS alignment
-- -----------------------------------------------------------------------------
ALTER TABLE IF EXISTS public.reviews
  ADD COLUMN IF NOT EXISTS title TEXT,
  ADD COLUMN IF NOT EXISTS rating NUMERIC(3, 1),
  ADD COLUMN IF NOT EXISTS contains_spoilers BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();

ALTER TABLE IF EXISTS public.watchlist_items
  ADD COLUMN IF NOT EXISTS rating NUMERIC(3, 1),
  ADD COLUMN IF NOT EXISTS watched BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS added_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE UNIQUE INDEX IF NOT EXISTS idx_comment_reactions_comment_user_uniq
  ON public.comment_reactions (comment_id, user_id);

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'comments'
  ) THEN
    IF NOT EXISTS (
      SELECT 1 FROM pg_policies
      WHERE schemaname = 'public' AND tablename = 'comments' AND policyname = 'comments_owner_delete'
    ) THEN
      CREATE POLICY comments_owner_delete ON public.comments
        FOR DELETE USING (auth.uid() = user_id);
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM pg_policies
      WHERE schemaname = 'public' AND tablename = 'comments' AND policyname = 'comments_owner_update'
    ) THEN
      CREATE POLICY comments_owner_update ON public.comments
        FOR UPDATE USING (auth.uid() = user_id);
    END IF;
  END IF;

  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'watchlist_items'
  ) THEN
    IF NOT EXISTS (
      SELECT 1 FROM pg_policies
      WHERE schemaname = 'public' AND tablename = 'watchlist_items' AND policyname = 'watchlist_items_owner_update'
    ) THEN
      CREATE POLICY watchlist_items_owner_update ON public.watchlist_items
        FOR UPDATE USING (auth.uid() = user_id);
    END IF;
  END IF;
END $$;

COMMIT;
