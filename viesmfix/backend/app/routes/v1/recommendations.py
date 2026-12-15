"""
ViesMFlix Intelligent Recommendation Engine Router (/api/v1/recommendations/*)
Exposes all 9-signal hybrid recommendation capabilities and the 7 AI Discovery Features:
  1. Smart Recommendations       (GET  /for-you)
  2. Behavioral Signal Feedback  (POST /signal  — watch, like, watchlist, search, rate, skip)
  3. Mood-Based Discovery        (POST /mood)
  4. Natural Language Search     (POST /nl-search)
  5. Similar Movie Discovery     (GET  /similar/{movie_id})
  6. Smart Collections           (GET  /smart-collections)
  7. Personalized Summaries      (POST /personalized-summary)
"""

from __future__ import annotations

from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Body, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.security import get_optional_user
from app.services import recommendation_engine as rec_engine

router = APIRouter()


def _uid(user: Optional[Dict[str, Any]], explicit_uid: Optional[str] = None) -> str:
    if user and user.get("sub"):
        return str(user["sub"])
    if explicit_uid and explicit_uid.strip():
        return explicit_uid.strip()
    return "guest_explorer"


class BehavioralSignalIn(BaseModel):
    signal_type: str = Field(..., description="watch | like | watchlist | search | rate | skip")
    movie_id: Optional[int] = None
    title: Optional[str] = None
    genres: Optional[List[Any]] = None
    country: Optional[str] = None
    language: Optional[str] = None
    completion_pct: Optional[float] = Field(default=None, ge=0.0, le=100.0)
    rating: Optional[float] = Field(default=None, ge=0.5, le=10.0)
    query: Optional[str] = None
    reason: Optional[str] = None
    user_id: Optional[str] = None


class MoodDiscoveryIn(BaseModel):
    mood: str = Field(..., min_length=2, max_length=60)
    max_duration_minutes: Optional[int] = Field(default=None, ge=15, le=300)
    limit: int = Field(default=14, ge=1, le=30)
    user_id: Optional[str] = None


class NaturalLanguageSearchIn(BaseModel):
    query: str = Field(..., min_length=2, max_length=500)
    limit: int = Field(default=15, ge=1, le=30)
    user_id: Optional[str] = None


class PersonalizedSummaryIn(BaseModel):
    title: str = Field(..., min_length=1, max_length=200)
    overview: str = ""
    genres: Optional[List[Any]] = None
    release_year: Optional[str] = None
    runtime_minutes: Optional[int] = None
    original_language: Optional[str] = None
    user_id: Optional[str] = None


@router.get("/for-you")
async def get_smart_recommendations_for_you(
    limit: int = Query(16, ge=1, le=30),
    mood: Optional[str] = Query(None),
    max_duration_minutes: Optional[int] = Query(None, ge=15, le=300),
    user_id: Optional[str] = Query(None),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _uid(user, user_id)
    return await rec_engine.get_smart_recommendations(
        uid,
        db=db,
        limit=limit,
        mood=mood,
        max_duration_minutes=max_duration_minutes,
    )


@router.post("/signal")
async def record_user_signal(
    payload: BehavioralSignalIn,
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    """Records watch, completion %, like, watchlist, search, rating, or skip signals."""
    uid = _uid(user, payload.user_id)
    return rec_engine.record_behavioral_signal(
        uid,
        payload.signal_type,
        movie_id=payload.movie_id,
        title=payload.title,
        genres=payload.genres,
        country=payload.country,
        language=payload.language,
        completion_pct=payload.completion_pct,
        rating=payload.rating,
        query=payload.query,
        reason=payload.reason,
    )


@router.post("/mood")
async def mood_based_discovery(
    payload: MoodDiscoveryIn,
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _uid(user, payload.user_id)
    return await rec_engine.get_smart_recommendations(
        uid,
        db=db,
        limit=payload.limit,
        mood=payload.mood,
        max_duration_minutes=payload.max_duration_minutes,
    )


@router.post("/nl-search")
async def natural_language_movie_search(
    payload: NaturalLanguageSearchIn,
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _uid(user, payload.user_id)
    return await rec_engine.natural_language_search(
        uid,
        payload.query,
        db=db,
        limit=payload.limit,
    )


@router.get("/similar/{movie_id}")
async def get_similar_movies_hybrid(
    movie_id: int,
    limit: int = Query(12, ge=1, le=24),
    user_id: Optional[str] = Query(None),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _uid(user, user_id)
    return await rec_engine.discover_similar_movies(
        movie_id,
        user_id=uid,
        db=db,
        limit=limit,
    )


@router.get("/smart-collections")
async def get_smart_collections(
    user_id: Optional[str] = Query(None),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _uid(user, user_id)
    return await rec_engine.generate_smart_collections(uid, db=db)


@router.post("/personalized-summary")
async def create_personalized_summary(
    payload: PersonalizedSummaryIn,
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _uid(user, payload.user_id)
    return await rec_engine.generate_personalized_summary(
        uid,
        title=payload.title,
        overview=payload.overview,
        genres=payload.genres,
        release_year=payload.release_year,
        runtime_minutes=payload.runtime_minutes,
        original_language=payload.original_language,
        db=db,
    )
