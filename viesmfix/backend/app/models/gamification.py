from sqlalchemy import Column, String, Integer, Float, Boolean, ForeignKey, DateTime, JSON, Text, Enum
from sqlalchemy.orm import relationship
from sqlalchemy.sql import func
import enum
from .base import Base

class DifficultyLevel(enum.Enum):
    EASY = "EASY"
    MEDIUM = "MEDIUM"
    HARD = "HARD"
    EXPERT = "EXPERT"
    MASTER = "MASTER"
    LEGEND = "LEGEND"

class RarityTier(enum.Enum):
    COMMON = "COMMON"
    RARE = "RARE"
    EPIC = "EPIC"
    LEGENDARY = "LEGENDARY"

class QuizType(enum.Enum):
    TRIVIA = "TRIVIA"
    CHARACTER = "CHARACTER"
    ACTOR = "ACTOR"
    SCENE = "SCENE"
    QUOTE = "QUOTE"
    SOUNDTRACK = "SOUNDTRACK"
    DIRECTOR = "DIRECTOR"
    TIMELINE = "TIMELINE"
    EMOJI = "EMOJI"
    PICTURE = "PICTURE"
    TRUE_FALSE = "TRUE_FALSE"

class MovieQuiz(Base):
    __tablename__ = "movie_quizzes"
    id = Column(Integer, primary_key=True, index=True)
    movie_id = Column(Integer, index=True) # Linked to a movie
    title = Column(String)
    quiz_type = Column(Enum(QuizType))
    difficulty = Column(Enum(DifficultyLevel))
    is_published = Column(Boolean, default=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    
    questions = relationship("QuizQuestion", back_populates="quiz")

class QuizQuestion(Base):
    __tablename__ = "quiz_questions"
    id = Column(Integer, primary_key=True, index=True)
    quiz_id = Column(Integer, ForeignKey("movie_quizzes.id"))
    question_text = Column(Text)
    media_url = Column(String, nullable=True) # For Image/Scene/Audio quizzes
    points = Column(Integer, default=10)
    time_limit_seconds = Column(Integer, default=15)
    
    quiz = relationship("MovieQuiz", back_populates="questions")
    answers = relationship("QuizAnswer", back_populates="question")

class QuizAnswer(Base):
    __tablename__ = "quiz_answers"
    id = Column(Integer, primary_key=True, index=True)
    question_id = Column(Integer, ForeignKey("quiz_questions.id"))
    answer_text = Column(String)
    is_correct = Column(Boolean, default=False)
    explanation = Column(Text, nullable=True) # AI explains why it's correct
    
    question = relationship("QuizQuestion", back_populates="answers")

class UserXP(Base):
    __tablename__ = "user_xp"
    user_id = Column(String, primary_key=True) # UUID from Auth
    total_xp = Column(Integer, default=0)
    current_level = Column(Integer, default=1) # Scaled 1-100
    level_title = Column(String, default="Beginner")
    last_updated = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now())

class UserStreak(Base):
    __tablename__ = "user_streaks"
    user_id = Column(String, primary_key=True)
    current_streak = Column(Integer, default=0)
    longest_streak = Column(Integer, default=0)
    streak_freezes = Column(Integer, default=0)
    last_active_date = Column(DateTime(timezone=True))

class XPTransaction(Base):
    __tablename__ = "xp_transactions"
    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(String, index=True)
    amount = Column(Integer)
    source = Column(String) # 'WATCH_MOVIE', 'QUIZ_WIN', 'COMMENT', 'RATING'
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class QuizAttempt(Base):
    __tablename__ = "quiz_attempts"
    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(String, index=True)
    quiz_id = Column(Integer, ForeignKey("movie_quizzes.id"))
    score = Column(Integer, default=0)
    accuracy_percentage = Column(Float, default=0.0)
    time_taken_seconds = Column(Integer)
    completed_at = Column(DateTime(timezone=True), server_default=func.now())

class Badge(Base):
    __tablename__ = "badges"
    id = Column(Integer, primary_key=True, index=True)
    name = Column(String) # e.g., "Marvel Master"
    description = Column(String)
    icon_url = Column(String)
    rarity = Column(Enum(RarityTier), default=RarityTier.COMMON)
    required_xp = Column(Integer, nullable=True)
    required_movie_collection_id = Column(Integer, nullable=True)

class UserAchievement(Base):
    __tablename__ = "achievements"
    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(String, index=True)
    badge_id = Column(Integer, ForeignKey("badges.id"))
    unlocked_at = Column(DateTime(timezone=True), server_default=func.now())

class DailyChallenge(Base):
    __tablename__ = "daily_challenges"
    id = Column(Integer, primary_key=True, index=True)
    title = Column(String) # e.g. "Complete 3 Quizzes"
    target_count = Column(Integer)
    xp_reward = Column(Integer)
    active_date = Column(DateTime(timezone=True))

class Leaderboard(Base):
    __tablename__ = "leaderboards"
    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(String, index=True)
    scope = Column(String) # GLOBAL, COUNTRY, CITY, FRIENDS
    scope_value = Column(String, nullable=True) # e.g. "UK", "London"
    rank = Column(Integer)
    score = Column(Integer)
    period = Column(String) # ALL_TIME, MONTHLY, WEEKLY, DAILY
    last_updated = Column(DateTime(timezone=True), server_default=func.now())
