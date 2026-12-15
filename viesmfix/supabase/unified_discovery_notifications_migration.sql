-- ============================================================================
-- ViesMFix: Unified Entertainment Discovery & Availability Notifications
-- Safe, additive, idempotent migration. Preserves all existing tables & data.
-- ============================================================================

-- ── 1. Granular Publication & Discovery Flags on movies ─────────────────────
ALTER TABLE public.movies
    ADD COLUMN IF NOT EXISTS allow_public_discovery   BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS show_in_featured         BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS show_in_recommendations  BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS show_in_coming_soon      BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS allow_notifications      BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS scheduled_release_at     TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS rights_verified          BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS trailer_url              TEXT;

-- ── 2. Granular Publication & Discovery Flags on tv_series ──────────────────
ALTER TABLE public.tv_series
    ADD COLUMN IF NOT EXISTS allow_public_discovery   BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS show_in_featured         BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS show_in_recommendations  BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS show_in_coming_soon      BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS allow_notifications      BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS scheduled_release_at     TIMESTAMPTZ;

-- ── 3. Availability Notification Subscriptions ("Notify Me") ────────────────
CREATE TABLE IF NOT EXISTS public.availability_subscriptions (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id      UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    media_type   TEXT NOT NULL CHECK (media_type IN ('movie', 'tv', 'episode')),
    content_id   BIGINT NOT NULL,
    tmdb_id      INTEGER,
    title        TEXT NOT NULL,
    notified_at  TIMESTAMPTZ,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(user_id, media_type, content_id)
);

CREATE INDEX IF NOT EXISTS idx_avail_subs_lookup
    ON public.availability_subscriptions(media_type, content_id)
    WHERE notified_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_avail_subs_user
    ON public.availability_subscriptions(user_id, created_at DESC);

ALTER TABLE public.availability_subscriptions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users manage own availability subscriptions" ON public.availability_subscriptions;
CREATE POLICY "Users manage own availability subscriptions"
    ON public.availability_subscriptions FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);
