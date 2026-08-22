-- ==============================================================================
-- MOVIE DNA & TASTE INTELLIGENCE SCHEMA
-- ==============================================================================

CREATE TYPE personality_archetype AS ENUM (
    'EXPLORER', 'CLASSICIST', 'BLOCKBUSTER_FAN', 'CRITIC', 
    'EMOTIONAL', 'THRILLER_SEEKER', 'COMEDY_LOVER', 'INTELLECTUAL'
);

CREATE TABLE user_taste_vectors (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    -- Using JSONB to store dynamic genre weights (e.g. {"Action": 0.8, "Sci-Fi": 0.9})
    genre_affinity JSONB DEFAULT '{}'::jsonb,
    mood_affinity JSONB DEFAULT '{}'::jsonb,
    decade_affinity JSONB DEFAULT '{}'::jsonb,
    director_affinity JSONB DEFAULT '{}'::jsonb,
    actor_affinity JSONB DEFAULT '{}'::jsonb,
    language_affinity JSONB DEFAULT '{}'::jsonb,
    -- AI Generated Insights
    dominant_personality personality_archetype,
    secondary_personality personality_archetype,
    last_recalculated TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE taste_compatibility (
    id BIGSERIAL PRIMARY KEY,
    user_id_1 UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    user_id_2 UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    compatibility_score INT NOT NULL CHECK (compatibility_score BETWEEN 0 AND 100),
    shared_genres JSONB DEFAULT '[]'::jsonb,
    shared_directors JSONB DEFAULT '[]'::jsonb,
    ai_synergy_summary TEXT, -- e.g., "You both love 90s Psychological Thrillers"
    last_calculated TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id_1, user_id_2)
);

CREATE TABLE collaborative_watchlists (
    id BIGSERIAL PRIMARY KEY,
    user_id_1 UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    user_id_2 UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title VARCHAR(255) NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE collaborative_watchlist_movies (
    watchlist_id BIGINT REFERENCES collaborative_watchlists(id) ON DELETE CASCADE,
    movie_id INT NOT NULL,
    added_by UUID REFERENCES auth.users(id),
    ai_recommendation_reason TEXT, -- Why AI thinks BOTH will like it
    added_at TIMESTAMPTZ DEFAULT NOW(),
    PRIMARY KEY (watchlist_id, movie_id)
);

-- RLS
ALTER TABLE user_taste_vectors ENABLE ROW LEVEL SECURITY;
ALTER TABLE taste_compatibility ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view their own taste vectors" 
    ON user_taste_vectors FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can view compatibilities involving them" 
    ON taste_compatibility FOR SELECT 
    USING (auth.uid() = user_id_1 OR auth.uid() = user_id_2);
