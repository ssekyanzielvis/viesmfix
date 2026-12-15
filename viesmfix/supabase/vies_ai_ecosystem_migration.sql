-- ==============================================================================
-- VIESMFLIX AI HUB ("VIES AI") — INTELLIGENT ENTERTAINMENT, DISCOVERY &
-- CONTENT KNOWLEDGE ECOSYSTEM MIGRATION
-- Safe, idempotent, additive migration. Preserves all existing tables and data.
-- ==============================================================================

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ── 1. Extend / Ensure Movie DNA & Friend Compatibility Tables ───────────────

DO $$ BEGIN
    CREATE TYPE personality_archetype AS ENUM (
        'EXPLORER', 'CLASSICIST', 'BLOCKBUSTER_FAN', 'CRITIC',
        'EMOTIONAL', 'THRILLER_SEEKER', 'COMEDY_LOVER', 'INTELLECTUAL'
    );
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $$;

CREATE TABLE IF NOT EXISTS public.user_taste_vectors (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    genre_affinity JSONB DEFAULT '{}'::jsonb,
    mood_affinity JSONB DEFAULT '{}'::jsonb,
    decade_affinity JSONB DEFAULT '{}'::jsonb,
    director_affinity JSONB DEFAULT '{}'::jsonb,
    actor_affinity JSONB DEFAULT '{}'::jsonb,
    language_affinity JSONB DEFAULT '{}'::jsonb,
    dominant_personality personality_archetype,
    secondary_personality personality_archetype,
    last_recalculated TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.user_taste_vectors
    ADD COLUMN IF NOT EXISTS archetype_code TEXT NOT NULL DEFAULT 'THE_EXPLORER',
    ADD COLUMN IF NOT EXISTS secondary_archetype_code TEXT,
    ADD COLUMN IF NOT EXISTS confidence_score NUMERIC(5,2) NOT NULL DEFAULT 0.0,
    ADD COLUMN IF NOT EXISTS signals_count INTEGER NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS country_affinity JSONB NOT NULL DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS preferred_languages JSONB NOT NULL DEFAULT '["English"]'::jsonb,
    ADD COLUMN IF NOT EXISTS favorite_keywords JSONB NOT NULL DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS explicit_preferences JSONB NOT NULL DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS viewing_stats JSONB NOT NULL DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS ai_explanation TEXT,
    ADD COLUMN IF NOT EXISTS personalization_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS compatibility_sharing_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS ai_memory_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS spoiler_mode TEXT NOT NULL DEFAULT 'spoiler_free',
    ADD COLUMN IF NOT EXISTS preferred_ai_language TEXT NOT NULL DEFAULT 'en',
    ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE TABLE IF NOT EXISTS public.user_dna_history (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    archetype_code TEXT NOT NULL,
    secondary_archetype_code TEXT,
    confidence_score NUMERIC(5,2) NOT NULL DEFAULT 0.0,
    signals_count INTEGER NOT NULL DEFAULT 0,
    genre_affinity JSONB NOT NULL DEFAULT '{}'::jsonb,
    mood_affinity JSONB NOT NULL DEFAULT '{}'::jsonb,
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_user_dna_history_user_time
    ON public.user_dna_history(user_id, recorded_at DESC);

CREATE TABLE IF NOT EXISTS public.taste_compatibility (
    id BIGSERIAL PRIMARY KEY,
    user_id_1 UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    user_id_2 UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    compatibility_score INT NOT NULL CHECK (compatibility_score BETWEEN 0 AND 100),
    shared_genres JSONB DEFAULT '[]'::jsonb,
    shared_directors JSONB DEFAULT '[]'::jsonb,
    ai_synergy_summary TEXT,
    last_calculated TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id_1, user_id_2)
);

ALTER TABLE public.taste_compatibility
    ADD COLUMN IF NOT EXISTS confidence_score NUMERIC(5,2) NOT NULL DEFAULT 50.0,
    ADD COLUMN IF NOT EXISTS shared_favorites JSONB NOT NULL DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS shared_languages JSONB NOT NULL DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS complementary_genres JSONB NOT NULL DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS recommended_together JSONB NOT NULL DEFAULT '[]'::jsonb;

CREATE TABLE IF NOT EXISTS public.collaborative_watchlists (
    id BIGSERIAL PRIMARY KEY,
    user_id_1 UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    user_id_2 UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title VARCHAR(255) NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.collaborative_watchlist_movies (
    watchlist_id BIGINT REFERENCES public.collaborative_watchlists(id) ON DELETE CASCADE,
    movie_id INT NOT NULL,
    added_by UUID REFERENCES auth.users(id),
    ai_recommendation_reason TEXT,
    added_at TIMESTAMPTZ DEFAULT NOW(),
    PRIMARY KEY (watchlist_id, movie_id)
);

-- ── 2. AI Providers, Models, Feature Settings & Prompt Templates ─────────────

CREATE TABLE IF NOT EXISTS public.ai_provider_configs (
    provider_code TEXT PRIMARY KEY,
    display_name TEXT NOT NULL,
    is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    is_primary BOOLEAN NOT NULL DEFAULT FALSE,
    default_model TEXT NOT NULL,
    lightweight_model TEXT NOT NULL,
    capable_model TEXT NOT NULL,
    embedding_model TEXT,
    timeout_seconds INTEGER NOT NULL DEFAULT 25,
    max_output_tokens INTEGER NOT NULL DEFAULT 1024,
    temperature NUMERIC(3,2) NOT NULL DEFAULT 0.40,
    daily_budget_usd NUMERIC(10,2) NOT NULL DEFAULT 5.00,
    monthly_budget_usd NUMERIC(10,2) NOT NULL DEFAULT 50.00,
    global_free_access_mode BOOLEAN NOT NULL DEFAULT FALSE,
    emergency_kill_switch BOOLEAN NOT NULL DEFAULT FALSE,
    health_status TEXT NOT NULL DEFAULT 'healthy',
    last_health_check_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO public.ai_provider_configs (
    provider_code, display_name, is_enabled, is_primary,
    default_model, lightweight_model, capable_model, embedding_model,
    timeout_seconds, max_output_tokens, temperature, daily_budget_usd, monthly_budget_usd
) VALUES
    ('google_gemini', 'Google Gemini API', TRUE, TRUE,
     'gemini-2.5-flash', 'gemini-2.5-flash-lite', 'gemini-2.5-pro', 'gemini-embedding-001',
     25, 1200, 0.35, 5.00, 50.00),
    ('openai', 'OpenAI API (Optional Fallback)', FALSE, FALSE,
     'gpt-4o-mini', 'gpt-4o-mini', 'gpt-4o', 'text-embedding-3-small',
     25, 1200, 0.35, 5.00, 50.00),
    ('groq', 'Groq Fast Inference (Optional Fallback)', FALSE, FALSE,
     'openai/gpt-oss-20b', 'openai/gpt-oss-20b', 'openai/gpt-oss-120b', NULL,
     20, 1024, 0.35, 3.00, 30.00)
ON CONFLICT (provider_code) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.ai_feature_settings (
    feature_key TEXT PRIMARY KEY,
    display_name TEXT NOT NULL,
    category TEXT NOT NULL DEFAULT 'core',
    description TEXT,
    is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    min_tier TEXT NOT NULL DEFAULT 'FREE',
    free_daily_limit INTEGER NOT NULL DEFAULT 10,
    silver_daily_limit INTEGER NOT NULL DEFAULT 35,
    gold_daily_limit INTEGER NOT NULL DEFAULT 100,
    diamond_daily_limit INTEGER NOT NULL DEFAULT 300,
    cache_ttl_seconds INTEGER NOT NULL DEFAULT 86400,
    preferred_model_tier TEXT NOT NULL DEFAULT 'lightweight',
    allow_voice BOOLEAN NOT NULL DEFAULT TRUE,
    allow_external_resources BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO public.ai_feature_settings (
    feature_key, display_name, category, description, is_enabled, min_tier,
    free_daily_limit, silver_daily_limit, gold_daily_limit, diamond_daily_limit,
    cache_ttl_seconds, preferred_model_tier
) VALUES
    ('ask_ai', 'Ask Vies AI Assistant', 'assistant', 'Contextual multi-turn entertainment & knowledge assistant', TRUE, 'FREE', 8, 30, 100, 300, 3600, 'capable'),
    ('movie_dna', 'Movie DNA & Personality Engine', 'personalization', 'Behavioral 14-dimension taste vector & 12 entertainment archetypes', TRUE, 'FREE', 25, 60, 150, 500, 43200, 'deterministic'),
    ('smart_search', 'AI Natural-Language Smart Search', 'discovery', 'Hybrid semantic, keyword, and filter-aware catalog discovery', TRUE, 'FREE', 15, 50, 150, 400, 1800, 'lightweight'),
    ('movie_finder', 'Forgotten Movie & Series Finder', 'discovery', 'Identifies titles from remembered scenes, plot clues, or actors', TRUE, 'FREE', 5, 20, 60, 200, 86400, 'capable'),
    ('ai_recommendations', 'Explainable Hybrid Recommendations', 'personalization', 'Content, behavioral, collaborative & contextual recommendations', TRUE, 'FREE', 20, 60, 200, 500, 3600, 'deterministic'),
    ('mood_discovery', 'Mood & Viewing Time Discovery', 'discovery', 'Explicit mood and available time budget recommender', TRUE, 'FREE', 20, 60, 200, 500, 3600, 'lightweight'),
    ('deep_dive', 'AI Deep Dive Knowledge Hub', 'knowledge', 'Story, Historical, Scientific, Cultural & Production analysis', TRUE, 'FREE', 5, 25, 100, 300, 604800, 'capable'),
    ('resource_discovery', 'Verified External Resource Discovery', 'knowledge', 'Wikipedia, Wikidata, OpenAlex, Open Library & Internet Archive cards', TRUE, 'FREE', 10, 40, 120, 300, 604800, 'lightweight'),
    ('fact_check', 'Historical & Scientific Fact-Checking', 'knowledge', 'Evidence-graded claim verification with source citations', TRUE, 'FREE', 5, 25, 80, 250, 604800, 'capable'),
    ('player_assistant', 'In-Player AI Dialogue & Scene Assistant', 'playback', 'Timestamp and subtitle-aligned explanations during playback', TRUE, 'SILVER', 2, 20, 80, 250, 86400, 'lightweight'),
    ('episode_recaps', 'Spoiler-Safe Movie & Episode Recaps', 'playback', 'Catch-up summaries respecting user watch progress', TRUE, 'FREE', 5, 30, 100, 300, 604800, 'lightweight'),
    ('watch_planner', 'Personalized AI Watch Planner', 'personalization', 'Weekend marathon, family night, and evening viewing schedules', TRUE, 'FREE', 3, 15, 50, 150, 3600, 'lightweight'),
    ('friend_compatibility', 'Friend Compatibility & Group Watch', 'social', 'Consent-based taste comparison and multi-user group picks', TRUE, 'FREE', 10, 40, 120, 300, 3600, 'deterministic'),
    ('learning_mode', 'AI Educational Learning Mode', 'education', 'History, science, language & filmmaking lessons with glossaries', TRUE, 'FREE', 5, 25, 80, 250, 604800, 'capable'),
    ('ai_trivia', 'Grounded AI Trivia & Quizzes', 'gamification', 'Spoiler-safe verified trivia questions integrated with XP', TRUE, 'FREE', 5, 20, 60, 200, 86400, 'lightweight'),
    ('sports_intelligence', 'AI Live Sports & Tactical Analyst', 'sports', 'Quota-safe match previews, form analysis, and stat explanations', TRUE, 'FREE', 5, 25, 80, 250, 1800, 'lightweight'),
    ('news_intelligence', 'AI News Context & Source Analyst', 'news', 'Grounded news summaries, timelines, and fact vs opinion breakdown', TRUE, 'FREE', 10, 30, 100, 300, 3600, 'lightweight')
ON CONFLICT (feature_key) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.ai_prompt_templates (
    prompt_key TEXT PRIMARY KEY,
    display_name TEXT NOT NULL,
    version INTEGER NOT NULL DEFAULT 1,
    system_instruction TEXT NOT NULL,
    output_schema_hint TEXT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    updated_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO public.ai_prompt_templates (prompt_key, display_name, version, system_instruction) VALUES
    ('vies_ai_chat', 'Vies AI Core Assistant Prompt', 1,
     'You are Vies AI, the official intelligent entertainment, discovery, sports, and knowledge assistant for ViesMFlix. Ground every answer in the provided catalog, availability metadata, transcripts, sports data, news articles, and verified external resources. Never invent movie titles, match scores, or URLs. Always state clearly whether recommended content is Playable Now, Partially Available, Coming Soon, or Metadata Only, and strictly obey the user''s spoiler protection mode.'),
    ('deep_dive_analyst', 'Content Deep Dive & Fact Check Prompt', 1,
     'Analyze the provided movie, series, documentary, match, or news story across Story, Historical, Scientific, Cultural, and Production dimensions. Clearly separate verified facts from dramatic interpretation, and grade fact-check claims as Supported by evidence, Partially supported, Disputed, Fictional or dramatized, or Insufficient information.')
ON CONFLICT (prompt_key) DO NOTHING;

-- ── 3. AI Conversations & Messages (Strict Per-User Isolation) ───────────────

CREATE TABLE IF NOT EXISTS public.ai_conversations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title TEXT NOT NULL DEFAULT 'New Vies AI Conversation',
    context_type TEXT DEFAULT 'general',
    context_id TEXT,
    context_title TEXT,
    context_metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    spoiler_mode TEXT NOT NULL DEFAULT 'spoiler_free',
    language TEXT NOT NULL DEFAULT 'en',
    is_archived BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_ai_conversations_user_updated
    ON public.ai_conversations(user_id, updated_at DESC);

CREATE TABLE IF NOT EXISTS public.ai_messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    conversation_id UUID NOT NULL REFERENCES public.ai_conversations(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    role TEXT NOT NULL CHECK (role IN ('user', 'assistant', 'system', 'tool')),
    content TEXT NOT NULL,
    structured_cards JSONB NOT NULL DEFAULT '[]'::jsonb,
    sources JSONB NOT NULL DEFAULT '[]'::jsonb,
    suggested_followups JSONB NOT NULL DEFAULT '[]'::jsonb,
    tool_calls JSONB NOT NULL DEFAULT '[]'::jsonb,
    model_used TEXT,
    provider_used TEXT,
    tokens_in INTEGER NOT NULL DEFAULT 0,
    tokens_out INTEGER NOT NULL DEFAULT 0,
    cost_usd NUMERIC(10,6) NOT NULL DEFAULT 0.0,
    latency_ms INTEGER NOT NULL DEFAULT 0,
    cache_hit BOOLEAN NOT NULL DEFAULT FALSE,
    feedback_rating SMALLINT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_ai_messages_conv_time
    ON public.ai_messages(conversation_id, created_at ASC);

-- ── 4. Shared Content AI Insights Cache & RAG Knowledge Repository ───────────

CREATE TABLE IF NOT EXISTS public.content_ai_insights (
    cache_key TEXT PRIMARY KEY,
    content_type TEXT NOT NULL,
    content_id TEXT NOT NULL,
    content_title TEXT,
    insight_type TEXT NOT NULL,
    spoiler_mode TEXT NOT NULL DEFAULT 'spoiler_free',
    language TEXT NOT NULL DEFAULT 'en',
    payload_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    sources_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    model_used TEXT,
    is_admin_approved BOOLEAN NOT NULL DEFAULT FALSE,
    fetched_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ NOT NULL DEFAULT (NOW() + INTERVAL '7 days')
);

CREATE INDEX IF NOT EXISTS idx_content_ai_insights_lookup
    ON public.content_ai_insights(content_type, content_id, insight_type);

CREATE TABLE IF NOT EXISTS public.ai_knowledge_sources (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    source_code TEXT UNIQUE NOT NULL,
    name TEXT NOT NULL,
    source_type TEXT NOT NULL DEFAULT 'api',
    base_url TEXT,
    is_approved BOOLEAN NOT NULL DEFAULT TRUE,
    is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    documents_count INTEGER NOT NULL DEFAULT 0,
    chunks_count INTEGER NOT NULL DEFAULT 0,
    last_indexed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO public.ai_knowledge_sources (source_code, name, source_type, base_url, is_approved, is_enabled) VALUES
    ('viesmfix_catalog', 'ViesMFlix Unified Movies, Series & Multimedia Catalog', 'internal_db', 'internal://catalog', TRUE, TRUE),
    ('tmdb_metadata', 'TMDB Official Movie & TV Metadata', 'api', 'https://api.themoviedb.org/3', TRUE, TRUE),
    ('wikipedia_rest', 'Wikipedia & Wikimedia REST Knowledge API', 'api', 'https://en.wikipedia.org/api/rest_v1', TRUE, TRUE),
    ('openalex_academic', 'OpenAlex Academic & Scientific Research Catalog', 'api', 'https://api.openalex.org', TRUE, TRUE),
    ('openlibrary_books', 'Open Library Books & Literary Adaptations API', 'api', 'https://openlibrary.org', TRUE, TRUE),
    ('internet_archive', 'Internet Archive Public Domain Films, Texts & Audio', 'api', 'https://archive.org', TRUE, TRUE),
    ('api_football_sports', 'API-Football & Real-Time Sports Repository', 'internal_db', 'internal://sports', TRUE, TRUE)
ON CONFLICT (source_code) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.ai_knowledge_chunks (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    source_code TEXT NOT NULL,
    entity_type TEXT NOT NULL,
    entity_id TEXT NOT NULL,
    title TEXT NOT NULL,
    chunk_index INTEGER NOT NULL DEFAULT 0,
    content_text TEXT NOT NULL,
    metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    embedding_json JSONB,
    search_tsv TSVECTOR GENERATED ALWAYS AS (
        to_tsvector('english', coalesce(title, '') || ' ' || coalesce(content_text, ''))
    ) STORED,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (source_code, entity_type, entity_id, chunk_index)
);

CREATE INDEX IF NOT EXISTS idx_ai_knowledge_chunks_tsv
    ON public.ai_knowledge_chunks USING GIN (search_tsv);

-- ── 5. Personalization Feedback, Watch Plans, Saved Resources & Telemetry ────

CREATE TABLE IF NOT EXISTS public.user_recommendation_feedback (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    content_type TEXT NOT NULL DEFAULT 'movie',
    content_id TEXT NOT NULL,
    content_title TEXT,
    feedback_type TEXT NOT NULL CHECK (
        feedback_type IN ('interested', 'not_interested', 'already_watched', 'more_like_this', 'less_like_this')
    ),
    genres JSONB NOT NULL DEFAULT '[]'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, content_type, content_id)
);

CREATE TABLE IF NOT EXISTS public.ai_watch_plans (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    plan_type TEXT NOT NULL DEFAULT 'evening',
    mood TEXT,
    total_minutes INTEGER NOT NULL DEFAULT 120,
    items_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    reminder_at TIMESTAMPTZ,
    is_completed BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.saved_learning_resources (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    source_org TEXT NOT NULL,
    resource_type TEXT NOT NULL DEFAULT 'article',
    url TEXT NOT NULL,
    relevance_note TEXT,
    related_content_id TEXT,
    related_content_title TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, url)
);

CREATE TABLE IF NOT EXISTS public.ai_feedback (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    message_id UUID,
    feature_key TEXT NOT NULL DEFAULT 'ask_ai',
    rating TEXT NOT NULL CHECK (rating IN ('positive', 'negative', 'report')),
    issue_category TEXT,
    comment TEXT,
    status TEXT NOT NULL DEFAULT 'open',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.ai_usage_events (
    id BIGSERIAL PRIMARY KEY,
    user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    user_tier TEXT NOT NULL DEFAULT 'FREE',
    feature_key TEXT NOT NULL,
    provider_code TEXT NOT NULL DEFAULT 'google_gemini',
    model_used TEXT NOT NULL DEFAULT 'deterministic',
    tokens_in INTEGER NOT NULL DEFAULT 0,
    tokens_out INTEGER NOT NULL DEFAULT 0,
    cost_usd NUMERIC(10,6) NOT NULL DEFAULT 0.0,
    latency_ms INTEGER NOT NULL DEFAULT 0,
    cache_hit BOOLEAN NOT NULL DEFAULT FALSE,
    status TEXT NOT NULL DEFAULT 'success',
    error_message TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_ai_usage_events_user_date
    ON public.ai_usage_events(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_ai_usage_events_feature_date
    ON public.ai_usage_events(feature_key, created_at DESC);

CREATE TABLE IF NOT EXISTS public.ai_search_demand_logs (
    id BIGSERIAL PRIMARY KEY,
    user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    raw_query TEXT NOT NULL,
    parsed_intent JSONB NOT NULL DEFAULT '{}'::jsonb,
    total_matches INTEGER NOT NULL DEFAULT 0,
    playable_matches INTEGER NOT NULL DEFAULT 0,
    top_unplayable_title TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ── 6. Row-Level Security (RLS) Policies ─────────────────────────────────────

ALTER TABLE public.user_taste_vectors ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_dna_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.taste_compatibility ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.collaborative_watchlists ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.collaborative_watchlist_movies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ai_conversations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ai_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_recommendation_feedback ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ai_watch_plans ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.saved_learning_resources ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ai_feedback ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users manage own taste vectors" ON public.user_taste_vectors;
CREATE POLICY "Users manage own taste vectors"
    ON public.user_taste_vectors FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users read own dna history" ON public.user_dna_history;
CREATE POLICY "Users read own dna history"
    ON public.user_dna_history FOR SELECT
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users manage own compatibility" ON public.taste_compatibility;
CREATE POLICY "Users manage own compatibility"
    ON public.taste_compatibility FOR ALL
    USING (auth.uid() = user_id_1 OR auth.uid() = user_id_2);

DROP POLICY IF EXISTS "Users manage own collaborative watchlists" ON public.collaborative_watchlists;
CREATE POLICY "Users manage own collaborative watchlists"
    ON public.collaborative_watchlists FOR ALL
    USING (auth.uid() = user_id_1 OR auth.uid() = user_id_2);

DROP POLICY IF EXISTS "Users manage collaborative watchlist movies" ON public.collaborative_watchlist_movies;
CREATE POLICY "Users manage collaborative watchlist movies"
    ON public.collaborative_watchlist_movies FOR ALL
    USING (
        EXISTS (
            SELECT 1 FROM public.collaborative_watchlists cw
            WHERE cw.id = collaborative_watchlist_movies.watchlist_id
              AND (cw.user_id_1 = auth.uid() OR cw.user_id_2 = auth.uid())
        )
    );

DROP POLICY IF EXISTS "Users manage own ai conversations" ON public.ai_conversations;
CREATE POLICY "Users manage own ai conversations"
    ON public.ai_conversations FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users manage own ai messages" ON public.ai_messages;
CREATE POLICY "Users manage own ai messages"
    ON public.ai_messages FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users manage own recommendation feedback" ON public.user_recommendation_feedback;
CREATE POLICY "Users manage own recommendation feedback"
    ON public.user_recommendation_feedback FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users manage own watch plans" ON public.ai_watch_plans;
CREATE POLICY "Users manage own watch plans"
    ON public.ai_watch_plans FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users manage own saved learning resources" ON public.saved_learning_resources;
CREATE POLICY "Users manage own saved learning resources"
    ON public.saved_learning_resources FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users insert own ai feedback" ON public.ai_feedback;
CREATE POLICY "Users insert own ai feedback"
    ON public.ai_feedback FOR INSERT
    WITH CHECK (auth.uid() = user_id OR user_id IS NULL);
