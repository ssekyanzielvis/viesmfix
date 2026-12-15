"""Production Gamification, Quiz Engine, Gemini AI Generator, Free Watching Hours
Reward Ledger, Streak Engine, and Server-Authoritative Scoring Service.

Follows Single Responsibility & Open/Closed principles:
- Configurable XP/reward economy & level tiers.
- Atomic persistence in DATA_DIR/gamification_store.json.
- Server-authoritative quiz grading (never trusts client scores).
- Dispatches target & reward notifications via notifications.IN_MEMORY_NOTIFICATIONS.
"""

from __future__ import annotations

import copy
import json
import os
import re
import threading
import uuid
from datetime import date, datetime, timedelta, timezone
from typing import Any, Dict, List, Optional, Tuple

from app.services.ai_service import AIService
from app.services.catalog_store import DATA_DIR

GAMIFICATION_STORE_PATH = os.path.join(DATA_DIR, "gamification_store.json")
_LOCK = threading.RLock()

LEVEL_TIERS: List[Dict[str, Any]] = [
    {"level": 1, "name": "Beginner", "required_xp": 0},
    {"level": 2, "name": "Explorer", "required_xp": 500},
    {"level": 3, "name": "Movie Fan", "required_xp": 1500},
    {"level": 4, "name": "Critic", "required_xp": 4000},
    {"level": 5, "name": "Scholar", "required_xp": 10000},
    {"level": 6, "name": "Master", "required_xp": 25000},
    {"level": 7, "name": "Legend", "required_xp": 50000},
]

DEFAULT_ECONOMY: Dict[str, Any] = {
    "xp_per_correct_answer": 20,
    "max_score_bonus_xp": 100,
    "daily_streak_bonus_xp": 30,
    "watch_activity_xp": 15,
    "default_target_score_pct": 100.0,
    "default_free_watch_hours_reward": 2.0,
    "free_watch_expiry_days": 30,
    "max_xp_awards_per_minute": 10,
    "quiz_reward_cooldown_hours": 24,
}

DEFAULT_BADGES: List[Dict[str, Any]] = [
    {
        "id": 1,
        "name": "First Step",
        "description": "Completed your first movie or series quiz.",
        "rarity": "COMMON",
        "criteria": "first_quiz",
        "required_xp": 0,
    },
    {
        "id": 2,
        "name": "Perfectionist",
        "description": "Hit the target max score to unlock Free Watching Hours.",
        "rarity": "EPIC",
        "criteria": "target_score_hit",
        "required_xp": 0,
    },
    {
        "id": 3,
        "name": "Cinema Explorer",
        "description": "Earned at least 500 XP across quizzes and streaks.",
        "rarity": "RARE",
        "criteria": "xp_threshold",
        "required_xp": 500,
    },
    {
        "id": 4,
        "name": "Streak Keeper",
        "description": "Maintained a 3-day active watching/quiz streak.",
        "rarity": "RARE",
        "criteria": "streak_3",
        "required_xp": 0,
    },
    {
        "id": 5,
        "name": "Master Critic",
        "description": "Reached 4,000 XP and achieved Critic rank.",
        "rarity": "LEGENDARY",
        "criteria": "xp_threshold",
        "required_xp": 4000,
    },
]

DEFAULT_CHALLENGES: Dict[str, Dict[str, Any]] = {
    "1": {
        "id": 1,
        "title": "Cinema Streak Check-In",
        "description": "Check in today and play any movie trivia challenge.",
        "target_count": 1,
        "xp_reward": 50,
        "free_hours_reward": 0.5,
        "active_date": "2026-11-18",
        "created_at": "2026-11-18T00:00:00+00:00",
    },
    "2": {
        "id": 2,
        "title": "Perfectionist Bonus",
        "description": "Score 100% on a quiz to unlock 2 Free Watching Hours.",
        "target_count": 1,
        "xp_reward": 100,
        "free_hours_reward": 2.0,
        "active_date": "2026-11-18",
        "created_at": "2026-11-18T00:00:00+00:00",
    },
}

DEFAULT_QUIZZES: Dict[str, Dict[str, Any]] = {
    "1": {
        "id": 1,
        "movie_id": 27205,
        "movie_title": "Inception",
        "title": "Inception: Dream Architects Challenge",
        "quiz_type": "TRIVIA",
        "difficulty": "MEDIUM",
        "target_score_pct": 100.0,
        "free_watch_hours_reward": 2.0,
        "is_ai_generated": False,
        "is_published": True,
        "created_by": "system",
        "created_at": "2026-11-18T00:00:00+00:00",
        "updated_at": "2026-11-18T00:00:00+00:00",
        "questions": [
            {
                "id": 101,
                "question_text": "What personal totem does Dom Cobb use to tell dreams apart from reality?",
                "options": ["A spinning pewter top", "A silver pocket watch", "A loaded brass die", "A red chess bishop"],
                "correct_index": 0,
                "explanation": "Dom Cobb uses Mal's spinning top.",
                "points": 20,
                "time_limit_seconds": 20,
            },
            {
                "id": 102,
                "question_text": "Which Edith Piaf song serves as the synchronized kick cue across dream layers?",
                "options": ["La Vie En Rose", "Non, Je Ne Regrette Rien", "Padam Padam", "Milord"],
                "correct_index": 1,
                "explanation": "'Non, Je Ne Regrette Rien' alerts dreamers before the kick.",
                "points": 20,
                "time_limit_seconds": 20,
            },
            {
                "id": 103,
                "question_text": "Who directed and wrote Inception (2010)?",
                "options": ["Denis Villeneuve", "Christopher Nolan", "Ridley Scott", "Jonathan Nolan"],
                "correct_index": 1,
                "explanation": "Christopher Nolan wrote and directed Inception.",
                "points": 20,
                "time_limit_seconds": 20,
            },
        ],
    },
    "2": {
        "id": 2,
        "movie_id": 155,
        "movie_title": "The Dark Knight",
        "title": "Gotham Cinema Mastery Quiz",
        "quiz_type": "TRIVIA",
        "difficulty": "MEDIUM",
        "target_score_pct": 100.0,
        "free_watch_hours_reward": 2.0,
        "is_ai_generated": False,
        "is_published": True,
        "created_by": "system",
        "created_at": "2026-11-18T00:00:00+00:00",
        "updated_at": "2026-11-18T00:00:00+00:00",
        "questions": [
            {
                "id": 201,
                "question_text": "Which district attorney earns the nickname 'White Knight' of Gotham?",
                "options": ["Harvey Dent", "Lucius Fox", "James Gordon", "Bruce Wayne"],
                "correct_index": 0,
                "explanation": "Harvey Dent championed clean prosecution before becoming Two-Face.",
                "points": 20,
                "time_limit_seconds": 20,
            },
            {
                "id": 202,
                "question_text": "What technology does Lucius Fox refuse to keep active indefinitely?",
                "options": ["Tumbler stealth mode", "Citywide sonar surveillance", "Batpod EMP canon", "Grapnel launcher"],
                "correct_index": 1,
                "explanation": "Lucius Fox enters his name to destroy the citywide sonar machine.",
                "points": 20,
                "time_limit_seconds": 20,
            },
            {
                "id": 203,
                "question_text": "Who composed the score for The Dark Knight alongside Hans Zimmer?",
                "options": ["James Newton Howard", "Ludwig Goransson", "Alan Silvestri", "John Powell"],
                "correct_index": 0,
                "explanation": "Hans Zimmer and James Newton Howard co-composed the score.",
                "points": 20,
                "time_limit_seconds": 20,
            },
        ],
    },
    "3": {
        "id": 3,
        "movie_id": 157336,
        "movie_title": "Interstellar",
        "title": "Deep Space & Cinema Science Quiz",
        "quiz_type": "TRIVIA",
        "difficulty": "HARD",
        "target_score_pct": 100.0,
        "free_watch_hours_reward": 2.0,
        "is_ai_generated": False,
        "is_published": True,
        "created_by": "system",
        "created_at": "2026-11-18T00:00:00+00:00",
        "updated_at": "2026-11-18T00:00:00+00:00",
        "questions": [
            {
                "id": 301,
                "question_text": "Why does 1 hour on Miller's planet equal 7 years on Earth?",
                "options": ["Orbital solar flare", "Extreme gravitational time dilation near Gargantua", "Cryosleep clock drift", "Faster-than-light warp"],
                "correct_index": 1,
                "explanation": "Miller's planet orbits closely around the supermassive black hole Gargantua.",
                "points": 20,
                "time_limit_seconds": 20,
            },
            {
                "id": 302,
                "question_text": "What is the name of the witty former-Marine tactical robot aboard the Endurance?",
                "options": ["TARS", "R2-D2", "WALL-E", "JARVIS"],
                "correct_index": 0,
                "explanation": "TARS accompanies Cooper throughout the mission.",
                "points": 20,
                "time_limit_seconds": 20,
            },
            {
                "id": 303,
                "question_text": "Where does the NASA secret launch facility hide in Interstellar?",
                "options": ["Inside an underground NORAD-style silo beneath cornfields", "On an aircraft carrier", "Inside Mount Rushmore", "On the Moon"],
                "correct_index": 0,
                "explanation": "Professor Brand leads NASA secretly underground.",
                "points": 20,
                "time_limit_seconds": 20,
            },
        ],
    },
}


def _now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _today_str() -> str:
    return date.today().isoformat()


def _default_store() -> Dict[str, Any]:
    return {
        "counters": {"quiz": 100, "question": 1000, "badge": 10, "challenge": 10},
        "economy": dict(DEFAULT_ECONOMY),
        "quizzes": copy.deepcopy(DEFAULT_QUIZZES),
        "users": {},                # user_id -> {user_id, display_name, total_xp, free_watch_hours_balance, free_watch_expires_at, current_streak, longest_streak, streak_freezes, last_active_date, quizzes_completed}
        "xp_transactions": [],      # list of {id, user_id, amount, source, created_at}
        "attempts": [],             # list of {id, user_id, quiz_id, score, total_questions, correct_count, accuracy_percentage, xp_earned, hours_rewarded, time_taken_seconds, completed_at}
        "watch_hour_rewards": [],   # list of {id, user_id, quiz_id, quiz_title, hours_granted, expires_at, reason, created_at}
        "badges": copy.deepcopy({str(b["id"]): b for b in DEFAULT_BADGES}),
        "user_achievements": [],    # list of {user_id, badge_id, unlocked_at}
        "daily_challenges": copy.deepcopy(DEFAULT_CHALLENGES),
    }


def _load_store() -> Dict[str, Any]:
    with _LOCK:
        os.makedirs(DATA_DIR, exist_ok=True)
        if not os.path.exists(GAMIFICATION_STORE_PATH):
            data = _default_store()
            _save_store(data)
            return data
        try:
            with open(GAMIFICATION_STORE_PATH, "r", encoding="utf-8") as fh:
                data = json.load(fh)
            base = _default_store()
            changed = False
            for k, v in base.items():
                if k not in data:
                    data[k] = v
                    changed = True
            if not data.get("quizzes"):
                data["quizzes"] = base["quizzes"]
                changed = True
            if not data.get("daily_challenges"):
                data["daily_challenges"] = base["daily_challenges"]
                changed = True
            if changed:
                _save_store(data)
            return data
        except Exception:
            return _default_store()


def _save_store(data: Dict[str, Any]) -> None:
    with _LOCK:
        os.makedirs(DATA_DIR, exist_ok=True)
        tmp = f"{GAMIFICATION_STORE_PATH}.tmp"
        with open(tmp, "w", encoding="utf-8") as fh:
            json.dump(data, fh, indent=2, default=str)
        os.replace(tmp, GAMIFICATION_STORE_PATH)


def _next_id(store: Dict[str, Any], kind: str) -> int:
    val = int(store["counters"].get(kind, 100)) + 1
    store["counters"][kind] = val
    return val


def _push_notification(*, user_id: str, notif_type: str, title: str, body: str, reference_id: str) -> None:
    """Dispatch real in-app notification using existing notifications router store."""
    try:
        from app.routes.v1.notifications import IN_MEMORY_NOTIFICATIONS

        IN_MEMORY_NOTIFICATIONS.insert(0, {
            "id": str(uuid.uuid4()),
            "user_id": user_id,
            "type": notif_type,
            "title": title,
            "body": body,
            "is_read": False,
            "reference_id": reference_id,
            "target": "everyone" if user_id == "all" else "individual",
            "created_at": _now_iso(),
        })
    except Exception:
        pass


# ── Level & User Profile Helpers ──────────────────────────────────────────────

def compute_level_info(total_xp: int) -> Dict[str, Any]:
    xp = max(0, int(total_xp))
    current = LEVEL_TIERS[0]
    next_tier = LEVEL_TIERS[1] if len(LEVEL_TIERS) > 1 else None
    for idx, tier in enumerate(LEVEL_TIERS):
        if xp >= tier["required_xp"]:
            current = tier
            next_tier = LEVEL_TIERS[idx + 1] if idx + 1 < len(LEVEL_TIERS) else None
    if next_tier:
        span = max(1, next_tier["required_xp"] - current["required_xp"])
        progress = round(min(1.0, (xp - current["required_xp"]) / span), 4)
        next_xp = next_tier["required_xp"]
    else:
        progress = 1.0
        next_xp = current["required_xp"]
    return {
        "level": current["level"],
        "level_title": current["name"],
        "xp_for_current_level": current["required_xp"],
        "next_level_xp": next_xp,
        "level_progress": progress,
    }


def _ensure_user(store: Dict[str, Any], user_id: str, display_name: Optional[str] = None) -> Dict[str, Any]:
    u = store["users"].get(user_id)
    if not u:
        u = {
            "user_id": user_id,
            "display_name": display_name or (f"Player {user_id[:6]}" if user_id != "guest" else "Guest Viewer"),
            "total_xp": 0,
            "free_watch_hours_balance": 0.0,
            "free_watch_expires_at": None,
            "current_streak": 0,
            "longest_streak": 0,
            "streak_freezes": 1,
            "last_active_date": None,
            "quizzes_completed": 0,
            "updated_at": _now_iso(),
        }
        store["users"][user_id] = u
    elif display_name and not u.get("display_name"):
        u["display_name"] = display_name
    return u


def _unlock_eligible_badges(store: Dict[str, Any], user_id: str, *, target_hit: bool = False) -> List[Dict[str, Any]]:
    u = _ensure_user(store, user_id)
    owned = {(a["user_id"], int(a["badge_id"])) for a in store["user_achievements"]}
    newly_unlocked: List[Dict[str, Any]] = []
    now = _now_iso()

    for b in store["badges"].values():
        bid = int(b["id"])
        if (user_id, bid) in owned:
            continue
        criteria = b.get("criteria") or "xp_threshold"
        unlock = False
        if criteria == "first_quiz" and int(u.get("quizzes_completed", 0)) >= 1:
            unlock = True
        elif criteria == "target_score_hit" and target_hit:
            unlock = True
        elif criteria == "streak_3" and int(u.get("current_streak", 0)) >= 3:
            unlock = True
        elif criteria == "xp_threshold" and int(u.get("total_xp", 0)) >= int(b.get("required_xp", 0)):
            unlock = True

        if unlock:
            store["user_achievements"].append({"user_id": user_id, "badge_id": bid, "unlocked_at": now})
            newly_unlocked.append(dict(b))
    return newly_unlocked


def _is_xp_spam(store: Dict[str, Any], user_id: str, max_per_min: int) -> bool:
    cutoff = datetime.now(timezone.utc) - timedelta(minutes=1)
    recent = 0
    for tx in reversed(store["xp_transactions"][-200:]):
        if tx["user_id"] != user_id:
            continue
        try:
            ts = datetime.fromisoformat(tx["created_at"])
            if ts >= cutoff:
                recent += 1
        except Exception:
            pass
    return recent >= max_per_min


def record_daily_activity(user_id: str, display_name: Optional[str] = None) -> Dict[str, Any]:
    store = _load_store()
    u = _ensure_user(store, user_id, display_name)
    today = date.today()
    today_iso = today.isoformat()
    last_iso = u.get("last_active_date")
    econ = store["economy"]

    if last_iso == today_iso:
        _save_store(store)
        return {"streak_updated": False, "current_streak": u["current_streak"], "xp_added": 0}

    if last_iso == (today - timedelta(days=1)).isoformat():
        u["current_streak"] = int(u.get("current_streak", 0)) + 1
    elif last_iso and int(u.get("streak_freezes", 0)) > 0:
        u["streak_freezes"] = int(u["streak_freezes"]) - 1
        u["current_streak"] = int(u.get("current_streak", 0)) + 1
    else:
        u["current_streak"] = 1

    if u["current_streak"] > int(u.get("longest_streak", 0)):
        u["longest_streak"] = u["current_streak"]
    u["last_active_date"] = today_iso

    bonus = int(econ.get("daily_streak_bonus_xp", 30))
    if not _is_xp_spam(store, user_id, int(econ.get("max_xp_awards_per_minute", 10))):
        u["total_xp"] = int(u.get("total_xp", 0)) + bonus
        store["xp_transactions"].append({
            "id": str(uuid.uuid4()),
            "user_id": user_id,
            "amount": bonus,
            "source": "daily_streak",
            "created_at": _now_iso(),
        })
    else:
        bonus = 0

    _unlock_eligible_badges(store, user_id)
    u["updated_at"] = _now_iso()
    _save_store(store)
    return {"streak_updated": True, "current_streak": u["current_streak"], "xp_added": bonus}


# ── Quiz Management (Manual + Gemini AI Generation) ───────────────────────────

def list_quizzes(published_only: bool = True, sanitize_answers: bool = True) -> List[Dict[str, Any]]:
    store = _load_store()
    items = []
    for q in store["quizzes"].values():
        if published_only and not q.get("is_published", False):
            continue
        row = dict(q)
        qs = [dict(qn) for qn in (q.get("questions") or [])]
        if sanitize_answers:
            for qn in qs:
                qn.pop("correct_index", None)
        row["questions"] = qs
        row["question_count"] = len(qs)
        items.append(row)
    items.sort(key=lambda x: x.get("created_at") or "", reverse=True)
    return items


def get_quiz(quiz_id: int, sanitize_answers: bool = True) -> Optional[Dict[str, Any]]:
    store = _load_store()
    q = store["quizzes"].get(str(quiz_id))
    if not q:
        return None
    row = dict(q)
    qs = [dict(qn) for qn in (q.get("questions") or [])]
    if sanitize_answers:
        for qn in qs:
            qn.pop("correct_index", None)
    row["questions"] = qs
    row["question_count"] = len(qs)
    return row


def create_quiz(payload: Dict[str, Any], created_by: Optional[str] = None) -> Dict[str, Any]:
    store = _load_store()
    qid = _next_id(store, "quiz")
    now = _now_iso()
    econ = store["economy"]

    questions_clean: List[Dict[str, Any]] = []
    for idx, qn in enumerate(payload.get("questions") or [], start=1):
        opts = [str(o).strip() for o in (qn.get("options") or []) if str(o).strip()]
        if len(opts) < 2:
            raise ValueError(f"Question {idx} must have at least 2 options")
        cidx = int(qn.get("correct_index", 0))
        if cidx < 0 or cidx >= len(opts):
            cidx = 0
        questions_clean.append({
            "id": _next_id(store, "question"),
            "question_text": str(qn["question_text"]).strip(),
            "options": opts,
            "correct_index": cidx,
            "explanation": str(qn.get("explanation") or "").strip(),
            "points": int(qn.get("points") or econ.get("xp_per_correct_answer", 20)),
            "time_limit_seconds": int(qn.get("time_limit_seconds") or 20),
        })

    quiz = {
        "id": qid,
        "movie_id": int(payload.get("movie_id") or 0),
        "movie_title": (payload.get("movie_title") or payload.get("title") or "Untitled").strip(),
        "title": payload["title"].strip(),
        "quiz_type": str(payload.get("quiz_type") or "TRIVIA").upper(),
        "difficulty": str(payload.get("difficulty") or "MEDIUM").upper(),
        "target_score_pct": float(payload.get("target_score_pct") if payload.get("target_score_pct") is not None else econ.get("default_target_score_pct", 100.0)),
        "free_watch_hours_reward": float(payload.get("free_watch_hours_reward") if payload.get("free_watch_hours_reward") is not None else econ.get("default_free_watch_hours_reward", 2.0)),
        "is_ai_generated": bool(payload.get("is_ai_generated", False)),
        "is_published": False,
        "questions": questions_clean,
        "created_by": created_by,
        "created_at": now,
        "updated_at": now,
    }
    store["quizzes"][str(qid)] = quiz
    _save_store(store)
    return quiz


def update_quiz(quiz_id: int, updates: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    store = _load_store()
    q = store["quizzes"].get(str(quiz_id))
    if not q:
        return None
    for k in ("title", "movie_title", "movie_id", "quiz_type", "difficulty", "target_score_pct", "free_watch_hours_reward"):
        if k in updates and updates[k] is not None:
            q[k] = updates[k]
    if "questions" in updates and updates["questions"] is not None:
        cleaned = []
        for qn in updates["questions"]:
            opts = [str(o).strip() for o in (qn.get("options") or []) if str(o).strip()]
            cidx = max(0, min(int(qn.get("correct_index", 0)), max(0, len(opts) - 1)))
            cleaned.append({
                "id": qn.get("id") or _next_id(store, "question"),
                "question_text": str(qn["question_text"]).strip(),
                "options": opts,
                "correct_index": cidx,
                "explanation": str(qn.get("explanation") or "").strip(),
                "points": int(qn.get("points") or 20),
                "time_limit_seconds": int(qn.get("time_limit_seconds") or 20),
            })
        q["questions"] = cleaned
    q["updated_at"] = _now_iso()
    _save_store(store)
    return q


def publish_quiz(quiz_id: int, publish: bool = True) -> Tuple[Optional[Dict[str, Any]], Optional[str]]:
    store = _load_store()
    q = store["quizzes"].get(str(quiz_id))
    if not q:
        return None, "Quiz not found"
    if publish and len(q.get("questions") or []) == 0:
        return None, "Cannot publish a quiz with 0 questions"

    was_published = bool(q.get("is_published", False))
    q["is_published"] = bool(publish)
    q["updated_at"] = _now_iso()
    _save_store(store)

    if publish and not was_published:
        hours = q.get("free_watch_hours_reward", 2.0)
        target = q.get("target_score_pct", 100.0)
        _push_notification(
            user_id="all",
            notif_type="gamification_target",
            title=f"Quiz Challenge: Unlock {hours:g} Free Watching Hours",
            body=f"Score {target:g}% or higher on '{q['title']}' ({q.get('movie_title') or 'Featured'}) to unlock {hours:g} Free Watching Hours + XP!",
            reference_id=f"quiz_{quiz_id}",
        )

    return q, None


def delete_quiz(quiz_id: int) -> bool:
    store = _load_store()
    if str(quiz_id) not in store["quizzes"]:
        return False
    del store["quizzes"][str(quiz_id)]
    _save_store(store)
    return True


async def generate_ai_quiz(
    *,
    movie_title: str,
    movie_id: int = 0,
    quiz_type: str = "TRIVIA",
    difficulty: str = "MEDIUM",
    question_count: int = 5,
    target_score_pct: float = 100.0,
    free_watch_hours_reward: float = 2.0,
    created_by: Optional[str] = None,
) -> Dict[str, Any]:
    """Generate a structured movie/series quiz using Gemini AI with deterministic fallback."""
    count = max(1, min(int(question_count), 15))
    prompt = (
        f"Create {count} {difficulty} multiple-choice {quiz_type} trivia questions about the movie or TV series '{movie_title}'. "
        "Respond ONLY with a valid JSON array (no markdown fences) where each object has exact keys: "
        '{"question_text": string, "options": [4 distinct option strings], "correct_index": integer 0-3, "explanation": string}.'
    )
    raw = await AIService._gemini(prompt, max_tokens=1600)
    parsed_questions: List[Dict[str, Any]] = []
    ai_used = False

    if raw:
        cleaned = re.sub(r"^```(?:json)?\s*|\s*```$", "", raw.strip(), flags=re.I | re.S).strip()
        try:
            candidate = json.loads(cleaned)
            if isinstance(candidate, list):
                for item in candidate[:count]:
                    opts = item.get("options") or []
                    if isinstance(item, dict) and item.get("question_text") and len(opts) >= 2:
                        parsed_questions.append({
                            "question_text": str(item["question_text"]),
                            "options": [str(o) for o in opts[:4]],
                            "correct_index": int(item.get("correct_index", 0)),
                            "explanation": str(item.get("explanation") or ""),
                            "points": 20 if difficulty == "EASY" else (30 if difficulty == "MEDIUM" else 40),
                            "time_limit_seconds": 20,
                        })
                ai_used = len(parsed_questions) > 0
        except Exception:
            parsed_questions = []

    if not parsed_questions:
        # Structured fallback when AI_API_KEY is not configured or unparseable
        templates = [
            (
                f"Which category best describes the central focus of '{movie_title}'?",
                ["Main storyline & key characters", "Unrelated documentary footage", "Live sports broadcast", "Audio-only podcast"],
                0,
                f"Created as a starter {quiz_type.lower()} question for {movie_title}; edit in CMS if needed.",
            ),
            (
                f"When watching '{movie_title}' in ViesMFix, reaching the target quiz score unlocks:",
                ["Free Watching Hours + XP", "Account deletion", "Disabled subtitles", "Lower video quality"],
                0,
                f"Scoring {target_score_pct:g}%+ unlocks {free_watch_hours_reward:g} Free Watching Hours.",
            ),
            (
                f"Which difficulty tier is configured for this '{movie_title}' challenge?",
                [difficulty.title(), "Offline Only", "Audio Track", "Trailer Cut"],
                0,
                f"This challenge is configured at {difficulty.title()} difficulty.",
            ),
        ]
        for idx in range(count):
            qt, opts, cidx, exp = templates[idx % len(templates)]
            if idx >= len(templates):
                qt = f"[{quiz_type.title()} #{idx + 1}] " + qt
            parsed_questions.append({
                "question_text": qt,
                "options": opts,
                "correct_index": cidx,
                "explanation": exp,
                "points": 20,
                "time_limit_seconds": 20,
            })

    quiz = create_quiz(
        {
            "movie_id": movie_id,
            "movie_title": movie_title,
            "title": f"{movie_title} — {quiz_type.title()} Challenge",
            "quiz_type": quiz_type,
            "difficulty": difficulty,
            "target_score_pct": target_score_pct,
            "free_watch_hours_reward": free_watch_hours_reward,
            "is_ai_generated": ai_used,
            "questions": parsed_questions,
        },
        created_by=created_by,
    )
    quiz["ai_provider_used"] = "gemini" if ai_used else "template_fallback"
    return quiz


# ── Server-Authoritative Quiz Scoring & Free Watching Hours Grant ─────────────

def submit_quiz_attempt(
    *,
    quiz_id: int,
    user_id: str,
    display_name: Optional[str],
    answers: List[Dict[str, Any]],
    time_taken_seconds: int,
) -> Tuple[Optional[Dict[str, Any]], Optional[str]]:
    store = _load_store()
    quiz = store["quizzes"].get(str(quiz_id))
    if not quiz:
        return None, "Quiz not found"
    if not quiz.get("is_published", False):
        return None, "Quiz is not published yet"

    questions = quiz.get("questions") or []
    if not questions:
        return None, "Quiz has no questions"

    answer_map = {int(a["question_id"]): int(a["selected_index"]) for a in answers if "question_id" in a and "selected_index" in a}
    econ = store["economy"]
    u = _ensure_user(store, user_id, display_name)

    correct_count = 0
    raw_points = 0
    review: List[Dict[str, Any]] = []

    for qn in questions:
        qid = int(qn["id"])
        selected = answer_map.get(qid, -1)
        correct_idx = int(qn["correct_index"])
        is_ok = selected == correct_idx
        if is_ok:
            correct_count += 1
            raw_points += int(qn.get("points") or econ.get("xp_per_correct_answer", 20))
        review.append({
            "question_id": qid,
            "question_text": qn["question_text"],
            "selected_index": selected,
            "correct_index": correct_idx,
            "is_correct": is_ok,
            "explanation": qn.get("explanation") or "",
        })

    total_q = len(questions)
    accuracy_pct = round((correct_count / total_q) * 100.0, 2)
    target_pct = float(quiz.get("target_score_pct", 100.0))
    target_achieved = accuracy_pct >= target_pct

    # Anti-cheat: cooldown on repeated free-watch rewards for the exact same quiz
    cooldown_hours = int(econ.get("quiz_reward_cooldown_hours", 24))
    cutoff = datetime.now(timezone.utc) - timedelta(hours=cooldown_hours)
    already_rewarded_recently = any(
        r["user_id"] == user_id
        and int(r.get("quiz_id") or 0) == int(quiz_id)
        and datetime.fromisoformat(r["created_at"]) >= cutoff
        for r in store["watch_hour_rewards"]
    )

    is_spam = _is_xp_spam(store, user_id, int(econ.get("max_xp_awards_per_minute", 10)))
    bonus_xp = int(econ.get("max_score_bonus_xp", 100)) if (target_achieved and not already_rewarded_recently) else 0
    xp_earned = 0 if is_spam else (raw_points + bonus_xp)

    hours_rewarded = 0.0
    if target_achieved and not already_rewarded_recently and not is_spam:
        hours_rewarded = float(quiz.get("free_watch_hours_reward", econ.get("default_free_watch_hours_reward", 2.0)))
        expiry_days = int(econ.get("free_watch_expiry_days", 30))
        expires_at = (datetime.now(timezone.utc) + timedelta(days=expiry_days)).isoformat()

        u["free_watch_hours_balance"] = round(float(u.get("free_watch_hours_balance", 0.0)) + hours_rewarded, 2)
        u["free_watch_expires_at"] = expires_at
        store["watch_hour_rewards"].insert(0, {
            "id": str(uuid.uuid4()),
            "user_id": user_id,
            "quiz_id": int(quiz_id),
            "quiz_title": quiz["title"],
            "hours_granted": hours_rewarded,
            "expires_at": expires_at,
            "reason": f"Achieved {accuracy_pct:g}% (target {target_pct:g}%)",
            "created_at": _now_iso(),
        })

    prev_level = compute_level_info(int(u.get("total_xp", 0)))["level"]
    u["total_xp"] = int(u.get("total_xp", 0)) + xp_earned
    u["quizzes_completed"] = int(u.get("quizzes_completed", 0)) + 1
    new_level_info = compute_level_info(u["total_xp"])
    leveled_up = new_level_info["level"] > prev_level

    if xp_earned > 0:
        store["xp_transactions"].append({
            "id": str(uuid.uuid4()),
            "user_id": user_id,
            "amount": xp_earned,
            "source": f"quiz_{quiz_id}",
            "created_at": _now_iso(),
        })

    attempt = {
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "quiz_id": int(quiz_id),
        "quiz_title": quiz["title"],
        "score": raw_points,
        "correct_count": correct_count,
        "total_questions": total_q,
        "accuracy_percentage": accuracy_pct,
        "xp_earned": xp_earned,
        "hours_rewarded": hours_rewarded,
        "target_score_pct": target_pct,
        "target_achieved": target_achieved,
        "time_taken_seconds": max(1, int(time_taken_seconds)),
        "completed_at": _now_iso(),
    }
    store["attempts"].insert(0, attempt)

    # Update streak silently
    today_iso = _today_str()
    if u.get("last_active_date") != today_iso:
        yesterday_iso = (date.today() - timedelta(days=1)).isoformat()
        u["current_streak"] = (int(u.get("current_streak", 0)) + 1) if u.get("last_active_date") == yesterday_iso else 1
        u["longest_streak"] = max(int(u.get("longest_streak", 0)), u["current_streak"])
        u["last_active_date"] = today_iso

    new_badges = _unlock_eligible_badges(store, user_id, target_hit=(hours_rewarded > 0))
    u["updated_at"] = _now_iso()
    _save_store(store)

    # Notify user of outcome vs Free Watching Hours target
    if hours_rewarded > 0:
        _push_notification(
            user_id=user_id,
            notif_type="gamification_reward",
            title=f"Target Achieved! +{hours_rewarded:g} Free Watching Hours",
            body=f"You scored {accuracy_pct:g}% on '{quiz['title']}' and unlocked {hours_rewarded:g} Free Watching Hours + {xp_earned} XP!",
            reference_id=f"quiz_{quiz_id}",
        )
    elif not target_achieved:
        _push_notification(
            user_id=user_id,
            notif_type="gamification_target",
            title=f"Score {target_pct:g}% to Unlock Free Watching Hours",
            body=f"You scored {accuracy_pct:g}% on '{quiz['title']}'. Reach {target_pct:g}% to unlock {quiz.get('free_watch_hours_reward', 2.0):g} Free Watching Hours!",
            reference_id=f"quiz_{quiz_id}",
        )

    return {
        "attempt": attempt,
        "review": review,
        "leveled_up": leveled_up,
        "level_info": new_level_info,
        "new_badges": new_badges,
        "free_watch_hours_balance": u["free_watch_hours_balance"],
    }, None


# ── Leaderboards, Challenges, Badges, Economy & Overviews ─────────────────────

def get_leaderboard(limit: int = 25) -> List[Dict[str, Any]]:
    """Real leaderboard strictly from actual users & attempts (zero fabricated entries)."""
    store = _load_store()
    rows = []
    for u in store["users"].values():
        lvl = compute_level_info(int(u.get("total_xp", 0)))
        rows.append({
            "user_id": u["user_id"],
            "display_name": u.get("display_name") or f"Player {u['user_id'][:6]}",
            "total_xp": int(u.get("total_xp", 0)),
            "level": lvl["level"],
            "level_title": lvl["level_title"],
            "current_streak": int(u.get("current_streak", 0)),
            "quizzes_completed": int(u.get("quizzes_completed", 0)),
            "free_watch_hours_balance": float(u.get("free_watch_hours_balance", 0.0)),
        })
    rows.sort(key=lambda x: (x["total_xp"], x["quizzes_completed"]), reverse=True)
    for idx, r in enumerate(rows[:limit], start=1):
        r["rank"] = idx
    return rows[:limit]


def get_user_profile(user_id: str, display_name: Optional[str] = None) -> Dict[str, Any]:
    store = _load_store()
    u = _ensure_user(store, user_id, display_name)
    _save_store(store)

    lvl = compute_level_info(int(u.get("total_xp", 0)))
    unlocked_ids = {int(a["badge_id"]): a["unlocked_at"] for a in store["user_achievements"] if a["user_id"] == user_id}
    badges_out = []
    for b in store["badges"].values():
        bid = int(b["id"])
        badges_out.append({
            **b,
            "is_unlocked": bid in unlocked_ids,
            "unlocked_at": unlocked_ids.get(bid),
        })

    rewards_history = [r for r in store["watch_hour_rewards"] if r["user_id"] == user_id][:20]
    recent_attempts = [a for a in store["attempts"] if a["user_id"] == user_id][:20]

    # Active target promos for published quizzes
    active_targets = [
        {
            "quiz_id": q["id"],
            "title": q["title"],
            "movie_title": q.get("movie_title") or q["title"],
            "target_score_pct": q.get("target_score_pct", 100.0),
            "free_watch_hours_reward": q.get("free_watch_hours_reward", 2.0),
            "difficulty": q.get("difficulty", "MEDIUM"),
        }
        for q in store["quizzes"].values()
        if q.get("is_published", False)
    ]

    lb = get_leaderboard(limit=100)
    my_rank = next((r["rank"] for r in lb if r["user_id"] == user_id), None)

    return {
        "user_id": user_id,
        "display_name": u["display_name"],
        "total_xp": int(u.get("total_xp", 0)),
        **lvl,
        "current_streak": int(u.get("current_streak", 0)),
        "longest_streak": int(u.get("longest_streak", 0)),
        "streak_freezes": int(u.get("streak_freezes", 0)),
        "quizzes_completed": int(u.get("quizzes_completed", 0)),
        "rank": my_rank,
        "free_watch_hours_balance": float(u.get("free_watch_hours_balance", 0.0)),
        "free_watch_expires_at": u.get("free_watch_expires_at"),
        "active_targets": active_targets,
        "badges": badges_out,
        "watch_hour_rewards": rewards_history,
        "recent_attempts": recent_attempts,
    }


def list_challenges() -> List[Dict[str, Any]]:
    store = _load_store()
    rows = list(store["daily_challenges"].values())
    rows.sort(key=lambda x: x.get("active_date") or "", reverse=True)
    return rows


def create_challenge(payload: Dict[str, Any]) -> Dict[str, Any]:
    store = _load_store()
    cid = _next_id(store, "challenge")
    rec = {
        "id": cid,
        "title": payload["title"].strip(),
        "description": (payload.get("description") or "").strip(),
        "target_count": int(payload.get("target_count") or 1),
        "xp_reward": int(payload.get("xp_reward") or 100),
        "free_hours_reward": float(payload.get("free_hours_reward") or 0.0),
        "active_date": payload.get("active_date") or _today_str(),
        "created_at": _now_iso(),
    }
    store["daily_challenges"][str(cid)] = rec
    _save_store(store)
    if rec["free_hours_reward"] > 0 or rec["xp_reward"] > 0:
        _push_notification(
            user_id="all",
            notif_type="gamification_target",
            title=f"Daily Challenge: {rec['title']}",
            body=f"Reward: +{rec['xp_reward']} XP" + (f" & {rec['free_hours_reward']:g} Free Watching Hours!" if rec["free_hours_reward"] > 0 else "!"),
            reference_id=f"challenge_{cid}",
        )
    return rec


def list_badges() -> List[Dict[str, Any]]:
    store = _load_store()
    return list(store["badges"].values())


def create_badge(payload: Dict[str, Any]) -> Dict[str, Any]:
    store = _load_store()
    bid = _next_id(store, "badge")
    rec = {
        "id": bid,
        "name": payload["name"].strip(),
        "description": (payload.get("description") or "").strip(),
        "rarity": str(payload.get("rarity") or "RARE").upper(),
        "criteria": str(payload.get("criteria") or "xp_threshold"),
        "required_xp": int(payload.get("required_xp") or 0),
    }
    store["badges"][str(bid)] = rec
    _save_store(store)
    return rec


def update_economy(updates: Dict[str, Any]) -> Dict[str, Any]:
    store = _load_store()
    for k, v in updates.items():
        if v is not None and k in store["economy"]:
            store["economy"][k] = v
    _save_store(store)
    return dict(store["economy"])


def get_admin_overview() -> Dict[str, Any]:
    store = _load_store()
    quizzes = list_quizzes(published_only=False, sanitize_answers=False)
    attempts = store["attempts"]
    total_attempts = len(attempts)
    avg_accuracy = round(sum(float(a["accuracy_percentage"]) for a in attempts) / total_attempts, 1) if total_attempts else 0.0
    total_xp_awarded = sum(int(tx["amount"]) for tx in store["xp_transactions"])
    total_free_hours_granted = round(sum(float(r["hours_granted"]) for r in store["watch_hour_rewards"]), 2)

    # Per-quiz analytics
    quiz_stats: List[Dict[str, Any]] = []
    for q in quizzes:
        q_att = [a for a in attempts if int(a["quiz_id"]) == int(q["id"])]
        q_avg = round(sum(float(a["accuracy_percentage"]) for a in q_att) / len(q_att), 1) if q_att else 0.0
        q_hrs = round(sum(float(a["hours_rewarded"]) for a in q_att), 2)
        quiz_stats.append({
            "quiz_id": q["id"],
            "title": q["title"],
            "movie_title": q.get("movie_title") or q["title"],
            "attempts": len(q_att),
            "avg_accuracy_pct": q_avg,
            "free_hours_unlocked": q_hrs,
            "target_score_pct": q.get("target_score_pct", 100.0),
            "is_published": q.get("is_published", False),
        })

    return {
        "kpis": {
            "total_quizzes": len(quizzes),
            "published_quizzes": sum(1 for q in quizzes if q.get("is_published")),
            "total_attempts": total_attempts,
            "avg_accuracy_pct": avg_accuracy,
            "total_xp_awarded": total_xp_awarded,
            "total_free_hours_granted": total_free_hours_granted,
        },
        "economy": store["economy"],
        "quizzes": quizzes,
        "quiz_analytics": quiz_stats,
        "leaderboard": get_leaderboard(limit=50),
        "challenges": list_challenges(),
        "badges": list_badges(),
        "recent_watch_hour_rewards": store["watch_hour_rewards"][:30],
    }
