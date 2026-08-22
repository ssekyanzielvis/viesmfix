-- =====================================================================
-- Enterprise Streaming Platform Database Extensions
-- Version: 1.0 (Enterprise-grade, Production-ready)
-- =====================================================================

-- 1. Admin Roles & Profile Extensions
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'admin_role') THEN
        CREATE TYPE admin_role AS ENUM (
            'super_admin',
            'content_admin',
            'moderator',
            'finance_admin',
            'support_agent',
            'auditor'
        );
    END IF;
END$$;

-- Add role column to profiles table
ALTER TABLE public.profiles 
ADD COLUMN IF NOT EXISTS role VARCHAR(50) DEFAULT NULL;

-- 2. Dynamic Subscription Tiers & Pricing
CREATE TABLE IF NOT EXISTS public.subscription_tiers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name VARCHAR(255) NOT NULL UNIQUE,
    description TEXT,
    duration_days INTEGER NOT NULL, -- e.g., 1 (daily), 7 (weekly), 30 (monthly), 365 (yearly), 99999 (lifetime)
    price DECIMAL(10, 2) NOT NULL CHECK (price >= 0.00),
    currency VARCHAR(3) DEFAULT 'USD',
    discount_percent DECIMAL(5, 2) DEFAULT 0.00 CHECK (discount_percent >= 0.00 AND discount_percent <= 100.00),
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Insert standard baseline tiers (managed through Admin CMS later)
INSERT INTO public.subscription_tiers (name, description, duration_days, price, currency, discount_percent, is_active)
VALUES
    ('Daily Pass', '24-hour full access to premium content', 1, 1.99, 'USD', 0.00, TRUE),
    ('Weekly Pass', '7 days of premium streaming', 7, 4.99, 'USD', 0.00, TRUE),
    ('Monthly Subscription', '30 days of high-definition streaming', 30, 9.99, 'USD', 0.00, TRUE),
    ('Annual Subscription', '365 days of 4K streaming (Best Value)', 365, 89.99, 'USD', 15.00, TRUE),
    ('Lifetime Access', 'Unlimited, forever premium access', 99999, 299.99, 'USD', 0.00, TRUE)
ON CONFLICT (name) DO NOTHING;

-- 3. Active User Subscriptions
CREATE TABLE IF NOT EXISTS public.user_subscriptions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    tier_id UUID REFERENCES public.subscription_tiers(id) ON DELETE SET NULL,
    status VARCHAR(50) NOT NULL CHECK (status IN ('active', 'expired', 'cancelled', 'pending')),
    starts_at TIMESTAMP WITH TIME ZONE NOT NULL,
    ends_at TIMESTAMP WITH TIME ZONE NOT NULL CHECK (ends_at >= starts_at),
    payment_method VARCHAR(50) DEFAULT 'stripe',
    payment_ref VARCHAR(255),
    auto_renew BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 4. Media Streams Mapping
CREATE TABLE IF NOT EXISTS public.media_streams (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    movie_id INTEGER REFERENCES public.movies(id) ON DELETE CASCADE,
    episode_id INTEGER, -- Maps to a custom episode layout if VOD is a TV series
    stream_url TEXT NOT NULL, -- HLS / DASH manifest url (e.g. R2 signed path)
    cloudflare_stream_id VARCHAR(255), -- If using Cloudflare Stream API
    drm_key_id TEXT,
    drm_license_url TEXT,
    is_premium BOOLEAN DEFAULT TRUE,
    watermark_enabled BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(movie_id, episode_id)
);

-- 5. Live Schedules (TV Channels, Sports, News)
CREATE TABLE IF NOT EXISTS public.live_schedules (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    title VARCHAR(255) NOT NULL,
    description TEXT,
    stream_url TEXT NOT NULL,
    category VARCHAR(50) NOT NULL CHECK (category IN ('sports', 'news', 'tv')),
    start_time TIMESTAMP WITH TIME ZONE NOT NULL,
    end_time TIMESTAMP WITH TIME ZONE NOT NULL CHECK (end_time > start_time),
    is_live BOOLEAN DEFAULT FALSE,
    archived_vod_id INTEGER REFERENCES public.movies(id) ON DELETE SET NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 6. Support Tickets & Real-time Messages
CREATE TABLE IF NOT EXISTS public.support_tickets (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    subject VARCHAR(255) NOT NULL,
    status VARCHAR(50) DEFAULT 'open' CHECK (status IN ('open', 'assigned', 'closed')),
    assigned_to UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.support_messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    ticket_id UUID NOT NULL REFERENCES public.support_tickets(id) ON DELETE CASCADE,
    sender_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    message TEXT NOT NULL,
    is_ai BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 7. Audit Logging of Admin Operations (Strict Auditor retention)
CREATE TABLE IF NOT EXISTS public.audit_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    admin_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    action_type VARCHAR(255) NOT NULL, -- e.g., 'CREATE_MOVIE', 'UPDATE_PRICING', 'GRANT_ROLE'
    target_table VARCHAR(255) NOT NULL,
    target_id VARCHAR(255),
    before_state JSONB,
    after_state JSONB,
    ip_address VARCHAR(45),
    user_agent TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 8. Feature Toggles & Runtime Settings
CREATE TABLE IF NOT EXISTS public.feature_flags (
    key VARCHAR(255) PRIMARY KEY,
    value JSONB NOT NULL,
    description TEXT,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Initialize default flags
INSERT INTO public.feature_flags (key, value, description)
VALUES 
    ('enable_subscriptions', 'true'::jsonb, 'Turn on paywall checking and subscription prompts'),
    ('global_subscription_kill_switch', 'false'::jsonb, 'Globally bypass the paywall and stream premium content for free'),
    ('enable_ai_moderation', 'true'::jsonb, 'Enables automatic sentiment/spam parsing for reviews'),
    ('enable_watch_parties', 'true'::jsonb, 'Activate multiplayer watchparty rooms')
ON CONFLICT (key) DO NOTHING;

-- 9. Marketing Banners & Advertisements
CREATE TABLE IF NOT EXISTS public.promotional_banners (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    title VARCHAR(255) NOT NULL,
    description TEXT,
    image_url TEXT NOT NULL,
    action_url TEXT,
    active BOOLEAN DEFAULT TRUE,
    priority INTEGER DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.advertisements (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    title VARCHAR(255) NOT NULL,
    video_url TEXT NOT NULL,
    duration_seconds INTEGER NOT NULL,
    target_genres JSONB, -- Genre tags matching advertisements to targets
    active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 10. Database Indexes for Performance
CREATE INDEX IF NOT EXISTS idx_user_subscriptions_user ON public.user_subscriptions(user_id);
CREATE INDEX IF NOT EXISTS idx_user_subscriptions_status ON public.user_subscriptions(status);
CREATE INDEX IF NOT EXISTS idx_media_streams_movie ON public.media_streams(movie_id);
CREATE INDEX IF NOT EXISTS idx_live_schedules_times ON public.live_schedules(start_time, end_time);
CREATE INDEX IF NOT EXISTS idx_support_tickets_user ON public.support_tickets(user_id);
CREATE INDEX IF NOT EXISTS idx_audit_logs_admin ON public.audit_logs(admin_id);
CREATE INDEX IF NOT EXISTS idx_audit_logs_created ON public.audit_logs(created_at DESC);

-- 11. Row Level Security Policies
ALTER TABLE public.subscription_tiers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_subscriptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.media_streams ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.live_schedules ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.support_tickets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.support_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.feature_flags ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.promotional_banners ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.advertisements ENABLE ROW LEVEL SECURITY;

-- Selects are generally allowed for active items
CREATE POLICY "Anyone can view active tiers" ON public.subscription_tiers 
    FOR SELECT USING (is_active = true OR EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role IS NOT NULL));

CREATE POLICY "Users can view own subscription" ON public.user_subscriptions 
    FOR SELECT USING (auth.uid() = user_id OR EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role IS NOT NULL));

CREATE POLICY "Anyone can view streams mapping" ON public.media_streams 
    FOR SELECT USING (true);

CREATE POLICY "Anyone can view live schedules" ON public.live_schedules 
    FOR SELECT USING (true);

CREATE POLICY "Users can manage own tickets" ON public.support_tickets 
    FOR ALL USING (auth.uid() = user_id OR EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role IS NOT NULL));

CREATE POLICY "Users can manage own messages" ON public.support_messages 
    FOR ALL USING (
        EXISTS (
            SELECT 1 FROM public.support_tickets 
            WHERE id = ticket_id AND (user_id = auth.uid() OR EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role IS NOT NULL))
        )
    );

CREATE POLICY "Auditors and admins can view audit logs" ON public.audit_logs 
    FOR SELECT USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role IS NOT NULL));

CREATE POLICY "Anyone can query feature flags" ON public.feature_flags 
    FOR SELECT USING (true);

CREATE POLICY "Anyone can view promos" ON public.promotional_banners 
    FOR SELECT USING (active = true);

CREATE POLICY "Anyone can view active ads" ON public.advertisements 
    FOR SELECT USING (active = true);

-- Administrative Write Rules (Insert/Update/Delete) for all tables
-- Any profile with a non-null role is treated as an administrator
CREATE POLICY "Admins can manage subscription tiers" ON public.subscription_tiers 
    FOR ALL USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role IN ('super_admin', 'finance_admin')));

CREATE POLICY "Admins can manage user subscriptions" ON public.user_subscriptions 
    FOR ALL USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role IN ('super_admin', 'finance_admin')));

CREATE POLICY "Admins can manage media streams" ON public.media_streams 
    FOR ALL USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role IN ('super_admin', 'content_admin')));

CREATE POLICY "Admins can manage live schedules" ON public.live_schedules 
    FOR ALL USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role IN ('super_admin', 'content_admin')));

CREATE POLICY "Admins can manage audit logs" ON public.audit_logs 
    FOR ALL USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'super_admin'));

CREATE POLICY "Admins can manage feature flags" ON public.feature_flags 
    FOR ALL USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role IN ('super_admin', 'content_admin')));

CREATE POLICY "Admins can manage promo banners" ON public.promotional_banners 
    FOR ALL USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role IN ('super_admin', 'content_admin')));

CREATE POLICY "Admins can manage ads" ON public.advertisements 
    FOR ALL USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role IN ('super_admin', 'content_admin')));
