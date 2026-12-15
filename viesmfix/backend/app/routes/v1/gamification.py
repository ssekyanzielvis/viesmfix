"""Gamification, Quiz Engine, AI Generation, Free Watching Hours Rewards,
Streaks, Challenges, Badges & Real Leaderboard FastAPI Router.
"""

from __future__ import annotations

from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field

from app.core.security import RoleChecker, get_current_user, get_optional_user
from app.services import gamification_store

router = APIRouter()
_ADMIN_DEPS = [Depends(RoleChecker(["super_admin", "content_admin", "admin"]))]


def _user_identity(user: Optional[dict]) -> tuple[str, Optional[str]]:
    if user and user.get("sub"):
        meta = user.get("user_metadata") or {}
        name = meta.get("full_name") or user.get("email") or None
        return str(user["sub"]), name
    return "guest", "Guest Viewer"


# ── Pydantic Schemas ──────────────────────────────────────────────────────────

class QuizQuestionIn(BaseModel):
    id: Optional[int] = None
    question_text: str = Field(..., min_length=3)
    options: List[str] = Field(..., min_length=2)
    correct_index: int = Field(0, ge=0)
    explanation: Optional[str] = ""
    points: Optional[int] = 20
    time_limit_seconds: Optional[int] = 20


class QuizCreateIn(BaseModel):
    movie_id: int = 0
    movie_title: Optional[str] = ""
    title: str = Field(..., min_length=2)
    quiz_type: str = "TRIVIA"
    difficulty: str = "MEDIUM"
    target_score_pct: float = Field(100.0, ge=1.0, le=100.0)
    free_watch_hours_reward: float = Field(2.0, ge=0.0, le=720.0)
    questions: List[QuizQuestionIn] = Field(default_factory=list)


class QuizUpdateIn(BaseModel):
    movie_id: Optional[int] = None
    movie_title: Optional[str] = None
    title: Optional[str] = None
    quiz_type: Optional[str] = None
    difficulty: Optional[str] = None
    target_score_pct: Optional[float] = Field(default=None, ge=1.0, le=100.0)
    free_watch_hours_reward: Optional[float] = Field(default=None, ge=0.0, le=720.0)
    questions: Optional[List[QuizQuestionIn]] = None


class AIGenerateQuizIn(BaseModel):
    movie_id: int = 0
    movie_title: str = Field(..., min_length=1)
    quiz_type: str = "TRIVIA"
    difficulty: str = "MEDIUM"
    question_count: int = Field(5, ge=1, le=15)
    target_score_pct: float = Field(100.0, ge=1.0, le=100.0)
    free_watch_hours_reward: float = Field(2.0, ge=0.0, le=720.0)


class PublishToggleIn(BaseModel):
    publish: bool = True


class AnswerSubmitItem(BaseModel):
    question_id: int
    selected_index: int


class QuizSubmitIn(BaseModel):
    answers: List[AnswerSubmitItem]
    time_taken_seconds: int = Field(30, ge=1)


class EconomyUpdateIn(BaseModel):
    xp_per_correct_answer: Optional[int] = Field(default=None, ge=1)
    max_score_bonus_xp: Optional[int] = Field(default=None, ge=0)
    daily_streak_bonus_xp: Optional[int] = Field(default=None, ge=0)
    watch_activity_xp: Optional[int] = Field(default=None, ge=0)
    default_target_score_pct: Optional[float] = Field(default=None, ge=1.0, le=100.0)
    default_free_watch_hours_reward: Optional[float] = Field(default=None, ge=0.0, le=720.0)
    free_watch_expiry_days: Optional[int] = Field(default=None, ge=1)
    quiz_reward_cooldown_hours: Optional[int] = Field(default=None, ge=1)


class ChallengeCreateIn(BaseModel):
    title: str = Field(..., min_length=2)
    description: Optional[str] = ""
    target_count: int = Field(1, ge=1)
    xp_reward: int = Field(100, ge=0)
    free_hours_reward: float = Field(0.0, ge=0.0)
    active_date: Optional[str] = None


class BadgeCreateIn(BaseModel):
    name: str = Field(..., min_length=2)
    description: Optional[str] = ""
    rarity: str = "RARE"
    criteria: str = "xp_threshold"
    required_xp: int = Field(0, ge=0)


# ── Public / Mobile App Endpoints ─────────────────────────────────────────────

@router.get("/profile")
async def get_gamification_profile(user: Optional[dict] = Depends(get_optional_user)):
    uid, name = _user_identity(user)
    return {"profile": gamification_store.get_user_profile(uid, name)}


@router.post("/streak/check-in")
async def streak_check_in(user: Optional[dict] = Depends(get_optional_user)):
    uid, name = _user_identity(user)
    return gamification_store.record_daily_activity(uid, name)


@router.get("/quizzes")
async def list_published_quizzes():
    items = gamification_store.list_quizzes(published_only=True, sanitize_answers=True)
    return {"quizzes": items, "total": len(items)}


@router.get("/quizzes/{quiz_id}")
async def get_quiz_for_play(quiz_id: int):
    quiz = gamification_store.get_quiz(quiz_id, sanitize_answers=True)
    if not quiz or not quiz.get("is_published", False):
        raise HTTPException(status_code=404, detail="Published quiz not found")
    return {"quiz": quiz}


@router.post("/quizzes/{quiz_id}/submit")
async def submit_quiz(
    quiz_id: int,
    payload: QuizSubmitIn,
    user: Optional[dict] = Depends(get_optional_user),
):
    uid, name = _user_identity(user)
    result, err = gamification_store.submit_quiz_attempt(
        quiz_id=quiz_id,
        user_id=uid,
        display_name=name,
        answers=[a.model_dump() for a in payload.answers],
        time_taken_seconds=payload.time_taken_seconds,
    )
    if err:
        raise HTTPException(status_code=404 if "not found" in err.lower() else 400, detail=err)
    return result


@router.get("/leaderboard")
async def get_leaderboard(
    scope: str = Query("GLOBAL"),
    period: str = Query("ALL_TIME"),
    limit: int = Query(25, ge=1, le=100),
):
    entries = gamification_store.get_leaderboard(limit=limit)
    return {"scope": scope, "period": period, "entries": entries}


@router.get("/challenges")
async def list_challenges():
    return {"challenges": gamification_store.list_challenges()}


@router.get("/badges")
async def list_badges():
    return {"badges": gamification_store.list_badges()}


# ── Admin CMS Endpoints ───────────────────────────────────────────────────────

@router.get("/admin/overview", dependencies=_ADMIN_DEPS)
async def admin_gamification_overview():
    return gamification_store.get_admin_overview()


@router.post("/admin/quizzes", dependencies=_ADMIN_DEPS)
async def admin_create_quiz(payload: QuizCreateIn, user: dict = Depends(get_current_user)):
    try:
        quiz = gamification_store.create_quiz(payload.model_dump(), created_by=user.get("sub"))
        return {"quiz": quiz}
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc


@router.post("/admin/quizzes/generate-ai", dependencies=_ADMIN_DEPS)
async def admin_generate_ai_quiz(payload: AIGenerateQuizIn, user: dict = Depends(get_current_user)):
    quiz = await gamification_store.generate_ai_quiz(
        movie_title=payload.movie_title,
        movie_id=payload.movie_id,
        quiz_type=payload.quiz_type,
        difficulty=payload.difficulty,
        question_count=payload.question_count,
        target_score_pct=payload.target_score_pct,
        free_watch_hours_reward=payload.free_watch_hours_reward,
        created_by=user.get("sub"),
    )
    return {"quiz": quiz}


@router.patch("/admin/quizzes/{quiz_id}", dependencies=_ADMIN_DEPS)
async def admin_update_quiz(quiz_id: int, payload: QuizUpdateIn):
    updated = gamification_store.update_quiz(quiz_id, payload.model_dump(exclude_unset=True))
    if not updated:
        raise HTTPException(status_code=404, detail="Quiz not found")
    return {"quiz": updated}


@router.post("/admin/quizzes/{quiz_id}/publish", dependencies=_ADMIN_DEPS)
async def admin_publish_quiz(quiz_id: int, payload: PublishToggleIn):
    quiz, err = gamification_store.publish_quiz(quiz_id, payload.publish)
    if err:
        raise HTTPException(status_code=404 if err == "Quiz not found" else 400, detail=err)
    return {"quiz": quiz}


@router.delete("/admin/quizzes/{quiz_id}", dependencies=_ADMIN_DEPS)
async def admin_delete_quiz(quiz_id: int):
    if not gamification_store.delete_quiz(quiz_id):
        raise HTTPException(status_code=404, detail="Quiz not found")
    return {"status": "deleted", "quiz_id": quiz_id}


@router.put("/admin/economy", dependencies=_ADMIN_DEPS)
async def admin_update_economy(payload: EconomyUpdateIn):
    economy = gamification_store.update_economy(payload.model_dump(exclude_unset=True))
    return {"economy": economy}


@router.post("/admin/challenges", dependencies=_ADMIN_DEPS)
async def admin_create_challenge(payload: ChallengeCreateIn):
    return {"challenge": gamification_store.create_challenge(payload.model_dump())}


@router.post("/admin/badges", dependencies=_ADMIN_DEPS)
async def admin_create_badge(payload: BadgeCreateIn):
    return {"badge": gamification_store.create_badge(payload.model_dump())}
