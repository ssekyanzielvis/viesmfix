-- ============================================================================
-- ViesMFix: Complete Gamification, AI Quiz Engine & Free Watching Hours Migration
-- Safe, additive, idempotent. Extends supabase/gamification_schema.sql.
-- ============================================================================

-- ── 1. Safe Enum Creation ───────────────────────────────────────────────────
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'quiz_difficulty') THEN
        CREATE TYPE quiz_difficulty AS ENUM ('EASY', 'MEDIUM', 'HARD', 'EXPERT', 'MASTER', 'LEGEND');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'quiz_category') THEN
        CREATE TYPE quiz_category AS ENUM (
            'TRIVIA', 'CHARACTER', 'ACTOR', 'SCENE', 'QUOTE',
            'SOUNDTRACK', 'DIRECTOR', 'TIMELINE', 'EMOJI', 'PICTURE', 'TRUE_FALSE'
        );
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'leaderboard_scope') THEN
        CREATE TYPE leaderboard_scope AS ENUM ('GLOBAL', 'COUNTRY', 'CITY', 'FRIENDS');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'leaderboard_period') THEN
        CREATE TYPE leaderboard_period AS ENUM ('ALL_TIME', 'MONTHLY', 'WEEKLY', 'DAILY');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'rarity_tier') THEN
        CREATE TYPE rarity_tier AS ENUM ('COMMON', 'RARE', 'EPIC', 'LEGENDARY');
    END IF;
END $$;

-- ── 2. Economy, Levels, Streaks & XP ────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.user_levels (
    level_name  VARCHAR(50) PRIMARY KEY,
    required_xp INT NOT NULL,
    icon_url    TEXT
);

INSERT INTO public.user_levels (level_name, required_xp) VALUES
    ('Beginner', 0),
    ('Explorer', 500),
    ('Movie Fan', 1500),
    ('Critic', 4000),
    ('Scholar', 10000),
    ('Master', 25000),
    ('Legend', 50000)
ON CONFLICT (level_name) DO UPDATE SET required_xp = EXCLUDED.required_xp;

CREATE TABLE IF NOT EXISTS public.user_xp (
    user_id       UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    total_xp      INT NOT NULL DEFAULT 0,
    current_level INT NOT NULL DEFAULT 1,
    level_title   VARCHAR(50) DEFAULT 'Beginner',
    last_updated  TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.user_xp
    ADD COLUMN IF NOT EXISTS free_watch_seconds_granted BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS free_watch_expires_at      TIMESTAMPTZ;

CREATE TABLE IF NOT EXISTS public.user_streaks (
    user_id          UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    current_streak   INT NOT NULL DEFAULT 0,
    longest_streak   INT NOT NULL DEFAULT 0,
    streak_freezes   INT NOT NULL DEFAULT 0,
    last_active_date DATE
);

CREATE TABLE IF NOT EXISTS public.xp_transactions (
    id         BIGSERIAL PRIMARY KEY,
    user_id    UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    amount     INT NOT NULL,
    source     VARCHAR(100) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_xp_tx_user_created ON public.xp_transactions(user_id, created_at DESC);

-- ── 3. Quiz Engine & Free Watch Hours Target ────────────────────────────────
CREATE TABLE IF NOT EXISTS public.movie_quizzes (
    id                      BIGSERIAL PRIMARY KEY,
    movie_id                INT NOT NULL DEFAULT 0,
    movie_title             TEXT,
    title                   VARCHAR(255) NOT NULL,
    quiz_type               TEXT NOT NULL DEFAULT 'TRIVIA',
    difficulty              TEXT NOT NULL DEFAULT 'MEDIUM',
    target_score_pct        DECIMAL(5,2) NOT NULL DEFAULT 100.00,
    free_watch_hours_reward NUMERIC(6,2) NOT NULL DEFAULT 2.00,
    is_ai_generated         BOOLEAN NOT NULL DEFAULT FALSE,
    is_published            BOOLEAN NOT NULL DEFAULT FALSE,
    created_by              UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    created_at              TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.movie_quizzes
    ADD COLUMN IF NOT EXISTS movie_title             TEXT,
    ADD COLUMN IF NOT EXISTS target_score_pct        DECIMAL(5,2) NOT NULL DEFAULT 100.00,
    ADD COLUMN IF NOT EXISTS free_watch_hours_reward NUMERIC(6,2) NOT NULL DEFAULT 2.00,
    ADD COLUMN IF NOT EXISTS is_ai_generated         BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS updated_at              TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE TABLE IF NOT EXISTS public.quiz_questions (
    id                 BIGSERIAL PRIMARY KEY,
    quiz_id            BIGINT NOT NULL REFERENCES public.movie_quizzes(id) ON DELETE CASCADE,
    question_text      TEXT NOT NULL,
    media_url          TEXT,
    points             INT NOT NULL DEFAULT 20,
    time_limit_seconds INT NOT NULL DEFAULT 20,
    sort_order         INT NOT NULL DEFAULT 0,
    created_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.quiz_answers (
    id             BIGSERIAL PRIMARY KEY,
    question_id    BIGINT NOT NULL REFERENCES public.quiz_questions(id) ON DELETE CASCADE,
    answer_text    TEXT NOT NULL,
    is_correct     BOOLEAN NOT NULL DEFAULT FALSE,
    ai_explanation TEXT
);

CREATE TABLE IF NOT EXISTS public.quiz_attempts (
    id                   BIGSERIAL PRIMARY KEY,
    user_id              UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    quiz_id              BIGINT NOT NULL REFERENCES public.movie_quizzes(id) ON DELETE CASCADE,
    score                INT NOT NULL DEFAULT 0,
    accuracy_percentage  DECIMAL(5,2) NOT NULL DEFAULT 0.00,
    xp_earned            INT NOT NULL DEFAULT 0,
    hours_rewarded       NUMERIC(6,2) NOT NULL DEFAULT 0.00,
    time_taken_seconds   INT NOT NULL DEFAULT 0,
    completed_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.quiz_attempts
    ADD COLUMN IF NOT EXISTS xp_earned      INT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS hours_rewarded NUMERIC(6,2) NOT NULL DEFAULT 0.00;

CREATE INDEX IF NOT EXISTS idx_quiz_attempts_user ON public.quiz_attempts(user_id, completed_at DESC);

-- ── 4. Badges, Achievements, Challenges, Rewards & Leaderboards ─────────────
CREATE TABLE IF NOT EXISTS public.badges (
    id                           BIGSERIAL PRIMARY KEY,
    name                         VARCHAR(100) NOT NULL,
    description                  TEXT,
    icon_url                     TEXT,
    rarity                       TEXT NOT NULL DEFAULT 'COMMON',
    required_xp                  INT,
    required_movie_collection_id INT
);

CREATE TABLE IF NOT EXISTS public.user_achievements (
    id          BIGSERIAL PRIMARY KEY,
    user_id     UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    badge_id    BIGINT NOT NULL REFERENCES public.badges(id) ON DELETE CASCADE,
    unlocked_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(user_id, badge_id)
);

CREATE TABLE IF NOT EXISTS public.quiz_rewards (
    id           BIGSERIAL PRIMARY KEY,
    badge_id     BIGINT REFERENCES public.badges(id) ON DELETE SET NULL,
    reward_type  VARCHAR(50),
    reward_value VARCHAR(100)
);

CREATE TABLE IF NOT EXISTS public.daily_challenges (
    id                 BIGSERIAL PRIMARY KEY,
    title              VARCHAR(255) NOT NULL,
    description        TEXT,
    target_count       INT NOT NULL DEFAULT 1,
    xp_reward          INT NOT NULL DEFAULT 100,
    free_hours_reward  NUMERIC(6,2) NOT NULL DEFAULT 0.00,
    active_date        DATE NOT NULL DEFAULT CURRENT_DATE
);

CREATE TABLE IF NOT EXISTS public.leaderboards (
    id           BIGSERIAL PRIMARY KEY,
    user_id      UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    scope        TEXT NOT NULL DEFAULT 'GLOBAL',
    scope_value  VARCHAR(100),
    rank         INT,
    score        INT NOT NULL DEFAULT 0,
    period       TEXT NOT NULL DEFAULT 'ALL_TIME',
    last_updated TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ── 5. Free Watching Hours Grant Ledger ─────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.user_watch_hour_rewards (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id       UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    quiz_id       BIGINT REFERENCES public.movie_quizzes(id) ON DELETE SET NULL,
    hours_granted NUMERIC(6,2) NOT NULL,
    expires_at    TIMESTAMPTZ,
    reason        TEXT,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_watch_hour_rewards_user ON public.user_watch_hour_rewards(user_id, created_at DESC);

-- ── 6. Row-Level Security ───────────────────────────────────────────────────
ALTER TABLE public.user_levels ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_xp ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_streaks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.xp_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.movie_quizzes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quiz_questions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quiz_answers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quiz_attempts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.badges ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_achievements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.daily_challenges ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.leaderboards ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_watch_hour_rewards ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read user_levels" ON public.user_levels;
CREATE POLICY "Public read user_levels" ON public.user_levels FOR SELECT USING (TRUE);

DROP POLICY IF EXISTS "Public read published quizzes" ON public.movie_quizzes;
CREATE POLICY "Public read published quizzes" ON public.movie_quizzes FOR SELECT USING (is_published = TRUE);

DROP POLICY IF EXISTS "Public read badges" ON public.badges;
CREATE POLICY "Public read badges" ON public.badges FOR SELECT USING (TRUE);

DROP POLICY IF EXISTS "Public read challenges" ON public.daily_challenges;
CREATE POLICY "Public read challenges" ON public.daily_challenges FOR SELECT USING (TRUE);

DROP POLICY IF EXISTS "Public read leaderboards" ON public.leaderboards;
CREATE POLICY "Public read leaderboards" ON public.leaderboards FOR SELECT USING (TRUE);

DROP POLICY IF EXISTS "Users read own xp" ON public.user_xp;
CREATE POLICY "Users read own xp" ON public.user_xp FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users read own streaks" ON public.user_streaks;
CREATE POLICY "Users read own streaks" ON public.user_streaks FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users manage own attempts" ON public.quiz_attempts;
CREATE POLICY "Users manage own attempts" ON public.quiz_attempts FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users read own achievements" ON public.user_achievements;
CREATE POLICY "Users read own achievements" ON public.user_achievements FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users read own watch hour rewards" ON public.user_watch_hour_rewards;
CREATE POLICY "Users read own watch hour rewards" ON public.user_watch_hour_rewards FOR SELECT USING (auth.uid() = user_id);
