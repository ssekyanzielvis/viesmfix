from sqlalchemy import Column, String, Integer, Float, Boolean, ForeignKey, DateTime, JSON, Text, Enum
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import relationship
from sqlalchemy.sql import func
import enum
from .base import Base

class PersonalityArchetype(enum.Enum):
    EXPLORER = "EXPLORER"
    CLASSICIST = "CLASSICIST"
    BLOCKBUSTER_FAN = "BLOCKBUSTER_FAN"
    CRITIC = "CRITIC"
    EMOTIONAL = "EMOTIONAL"
    THRILLER_SEEKER = "THRILLER_SEEKER"
    COMEDY_LOVER = "COMEDY_LOVER"
    INTELLECTUAL = "INTELLECTUAL"

class UserTasteVector(Base):
    __tablename__ = "user_taste_vectors"
    user_id = Column(String, primary_key=True) # UUID
    genre_affinity = Column(JSONB, default=dict)
    mood_affinity = Column(JSONB, default=dict)
    decade_affinity = Column(JSONB, default=dict)
    director_affinity = Column(JSONB, default=dict)
    actor_affinity = Column(JSONB, default=dict)
    language_affinity = Column(JSONB, default=dict)
    
    dominant_personality = Column(Enum(PersonalityArchetype), nullable=True)
    secondary_personality = Column(Enum(PersonalityArchetype), nullable=True)
    last_recalculated = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now())

class TasteCompatibility(Base):
    __tablename__ = "taste_compatibility"
    id = Column(Integer, primary_key=True, index=True)
    user_id_1 = Column(String, index=True)
    user_id_2 = Column(String, index=True)
    compatibility_score = Column(Integer) # 0-100
    shared_genres = Column(JSONB, default=list)
    shared_directors = Column(JSONB, default=list)
    ai_synergy_summary = Column(Text, nullable=True)
    last_calculated = Column(DateTime(timezone=True), server_default=func.now())

class CollaborativeWatchlist(Base):
    __tablename__ = "collaborative_watchlists"
    id = Column(Integer, primary_key=True, index=True)
    user_id_1 = Column(String)
    user_id_2 = Column(String)
    title = Column(String)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
