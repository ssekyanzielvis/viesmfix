"""
ViesMFlix AI Hub — Unified FastAPI Router (/api/v1/ai/*)
Implements all endpoints required by the Master Implementation Specification (Sections 5–58),
while preserving full backward compatibility with legacy AI endpoints.
"""

from __future__ import annotations

import json
import uuid
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Body, Depends, HTTPException, Query
from fastapi.responses import StreamingResponse
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.security import RoleChecker, get_current_user, get_optional_user
from app.services.ai_service import AIService
from app.services import vies_ai_engine

router = APIRouter()

require_admin_role = RoleChecker(["super_admin", "content_admin", "finance_admin", "support_admin"])


def _resolve_uid(user: Optional[Dict[str, Any]], payload: Optional[Dict[str, Any]] = None) -> str:
    if user and user.get("sub"):
        return str(user["sub"])
    if payload and payload.get("user_id"):
        return str(payload["user_id"])
    return "guest_explorer"


# ══════════════════════════════════════════════════════════════════════════════
# 1. CENTRAL VIES AI CONVERSATIONAL ASSISTANT & CONVERSATION HISTORY
# ══════════════════════════════════════════════════════════════════════════════

@router.post("/chat")
async def vies_ai_chat(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _resolve_uid(user, payload)
    message = str(payload.get("message") or payload.get("query") or "").strip()
    if not message:
        raise HTTPException(status_code=400, detail="Message cannot be empty.")

    return await vies_ai_engine.chat_with_vies_ai(
        user_id=uid,
        message=message,
        conversation_id=payload.get("conversation_id"),
        context_type=str(payload.get("context_type") or "general"),
        context_id=str(payload["context_id"]) if payload.get("context_id") is not None else None,
        context_metadata=payload.get("context_metadata") if isinstance(payload.get("context_metadata"), dict) else {},
        spoiler_mode=str(payload.get("spoiler_mode") or "spoiler_free"),
        language=str(payload.get("language") or "en"),
        db=db,
        user_claims=user,
    )


@router.post("/chat/stream")
async def vies_ai_chat_stream(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Server-Sent Events (SSE) streaming endpoint for Vies AI responses.
    """
    uid = _resolve_uid(user, payload)
    message = str(payload.get("message") or payload.get("query") or "").strip()
    if not message:
        raise HTTPException(status_code=400, detail="Message cannot be empty.")

    full_response = await vies_ai_engine.chat_with_vies_ai(
        user_id=uid,
        message=message,
        conversation_id=payload.get("conversation_id"),
        context_type=str(payload.get("context_type") or "general"),
        context_id=str(payload["context_id"]) if payload.get("context_id") is not None else None,
        context_metadata=payload.get("context_metadata") if isinstance(payload.get("context_metadata"), dict) else {},
        spoiler_mode=str(payload.get("spoiler_mode") or "spoiler_free"),
        language=str(payload.get("language") or "en"),
        db=db,
        user_claims=user,
    )

    async def _event_generator():
        reply_text = str(full_response.get("reply") or "")
        words = reply_text.split(" ")
        chunk_size = 6
        for i in range(0, len(words), chunk_size):
            token_chunk = " ".join(words[i : i + chunk_size]) + (" " if i + chunk_size < len(words) else "")
            yield f"data: {json.dumps({'type': 'delta', 'text': token_chunk})}\n\n"
        yield f"data: {json.dumps({'type': 'complete', 'payload': full_response})}\n\n"

    return StreamingResponse(_event_generator(), media_type="text/event-stream")


@router.get("/conversations")
async def list_user_conversations(
    user_id: Optional[str] = Query(None),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, {"user_id": user_id})
    store = vies_ai_engine.load_ai_store()
    convs = [
        c for c in store.get("conversations", {}).values()
        if str(c.get("user_id")) == uid and not c.get("is_archived")
    ]
    convs.sort(key=lambda x: str(x.get("last_message_at") or ""), reverse=True)
    return {"user_id": uid, "conversations": convs[:50]}


@router.get("/conversations/{conversation_id}")
async def get_conversation_detail(
    conversation_id: str,
    user_id: Optional[str] = Query(None),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, {"user_id": user_id})
    store = vies_ai_engine.load_ai_store()
    conv = store.get("conversations", {}).get(conversation_id)
    if not conv:
        raise HTTPException(status_code=404, detail="Conversation not found.")
    if str(conv.get("user_id")) not in (uid, "guest_explorer", "guest"):
        raise HTTPException(status_code=403, detail="Access denied to another user's conversation.")
    messages = store.get("messages", {}).get(conversation_id, [])
    return {"conversation": conv, "messages": messages}


@router.patch("/conversations/{conversation_id}")
async def update_conversation(
    conversation_id: str,
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, payload)
    store = vies_ai_engine.load_ai_store()
    conv = store.get("conversations", {}).get(conversation_id)
    if not conv:
        raise HTTPException(status_code=404, detail="Conversation not found.")
    if str(conv.get("user_id")) not in (uid, "guest_explorer", "guest"):
        raise HTTPException(status_code=403, detail="Access denied.")
    if "title" in payload and payload["title"]:
        conv["title"] = str(payload["title"]).strip()[:120]
    if "is_pinned" in payload:
        conv["is_pinned"] = bool(payload["is_pinned"])
    if "spoiler_mode" in payload:
        conv["spoiler_mode"] = str(payload["spoiler_mode"])
    if "language" in payload:
        conv["language"] = str(payload["language"])
    vies_ai_engine.save_ai_store(store)
    return {"ok": True, "conversation": conv}


@router.delete("/conversations/{conversation_id}")
async def delete_conversation(
    conversation_id: str,
    user_id: Optional[str] = Query(None),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, {"user_id": user_id})
    store = vies_ai_engine.load_ai_store()
    conv = store.get("conversations", {}).get(conversation_id)
    if not conv:
        return {"ok": True, "deleted": conversation_id}
    if str(conv.get("user_id")) not in (uid, "guest_explorer", "guest"):
        raise HTTPException(status_code=403, detail="Access denied.")
    store.get("conversations", {}).pop(conversation_id, None)
    store.get("messages", {}).pop(conversation_id, None)
    vies_ai_engine.save_ai_store(store)
    return {"ok": True, "deleted": conversation_id}


# ══════════════════════════════════════════════════════════════════════════════
# 2. AI SMART SEARCH & FORGOTTEN MOVIE FINDER (SECTIONS 10, 11)
# ══════════════════════════════════════════════════════════════════════════════

@router.post("/search")
async def smart_search_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, payload)
    query = str(payload.get("query") or "").strip()
    limit = int(payload.get("limit") or 15)
    return await vies_ai_engine.ai_smart_search(query=query, user_id=uid, limit=limit)


@router.post("/movie-finder")
async def forgotten_movie_finder_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, payload)
    clues = str(payload.get("clues") or payload.get("query") or payload.get("description") or "").strip()
    if not clues:
        raise HTTPException(status_code=400, detail="Please describe the scenes, plot clues, or characters you remember.")
    return await vies_ai_engine.forgotten_movie_finder(
        memory_clues=clues,
        era_hint=payload.get("era_hint"),
        language_hint=payload.get("language_hint"),
        content_type_hint=payload.get("content_type_hint"),
        user_id=uid,
    )


# ══════════════════════════════════════════════════════════════════════════════
# 3. GENUINE BEHAVIORAL MOVIE DNA ENGINE (SECTIONS 12, 13, 14)
# ══════════════════════════════════════════════════════════════════════════════

@router.get("/movie-dna")
async def get_user_movie_dna(
    user_id: Optional[str] = Query(None),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _resolve_uid(user, {"user_id": user_id})
    profile = await vies_ai_engine.calculate_user_movie_dna(uid, db=db, force_recalculate=False)
    recs = await vies_ai_engine.generate_explainable_recommendations(uid, db=db, limit=8)
    store = vies_ai_engine.load_ai_store()
    history = store.get("movie_dna_history", {}).get(uid, [])
    return {
        "profile": profile,
        "archetypes_catalog": list(vies_ai_engine.PERSONALITY_ARCHETYPES.values()),
        "recommendations": recs.get("recommendations", []),
        "taste_history": history,
    }


@router.post("/movie-dna/recalculate")
async def recalculate_movie_dna(
    payload: Dict[str, Any] = Body(default={}),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _resolve_uid(user, payload)
    profile = await vies_ai_engine.calculate_user_movie_dna(uid, db=db, force_recalculate=True)
    recs = await vies_ai_engine.generate_explainable_recommendations(uid, db=db, limit=8)
    return {"ok": True, "profile": profile, "recommendations": recs.get("recommendations", [])}


@router.post("/movie-dna/preferences")
async def save_movie_dna_preferences(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _resolve_uid(user, payload)
    fav_genres = payload.get("favorite_genres") or []
    fav_moods = payload.get("favorite_moods") or []
    pref_eras = payload.get("preferred_eras") or []
    share_compat = payload.get("share_compatibility_enabled")
    profile = await vies_ai_engine.update_movie_dna_preferences(
        user_id=uid,
        favorite_genres=fav_genres,
        favorite_moods=fav_moods,
        preferred_eras=pref_eras,
        share_compatibility_enabled=share_compat,
        db=db,
    )
    recs = await vies_ai_engine.generate_explainable_recommendations(uid, db=db, limit=8)
    return {"ok": True, "profile": profile, "recommendations": recs.get("recommendations", [])}


@router.post("/movie-dna/reset")
async def reset_movie_dna_endpoint(
    payload: Dict[str, Any] = Body(default={}),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, payload)
    opt_out = bool(payload.get("opt_out_personalization", False))
    profile = await vies_ai_engine.reset_user_movie_dna(uid, opt_out_personalization=opt_out)
    return {"ok": True, "profile": profile}


@router.get("/movie-dna/history")
async def get_movie_dna_history(
    user_id: Optional[str] = Query(None),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, {"user_id": user_id})
    store = vies_ai_engine.load_ai_store()
    return {
        "user_id": uid,
        "history": store.get("movie_dna_history", {}).get(uid, []),
    }


# ══════════════════════════════════════════════════════════════════════════════
# 4. HYBRID RECOMMENDATIONS, MOOD DISCOVERY & WATCH PLANNER (SECS 15, 16, 24)
# ══════════════════════════════════════════════════════════════════════════════

@router.get("/recommendations")
async def get_ai_recommendations(
    user_id: Optional[str] = Query(None),
    mood: Optional[str] = Query(None),
    max_minutes: Optional[int] = Query(None),
    content_type: Optional[str] = Query(None),
    playable_only: bool = Query(False),
    limit: int = Query(12),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _resolve_uid(user, {"user_id": user_id})
    return await vies_ai_engine.generate_explainable_recommendations(
        user_id=uid,
        db=db,
        limit=limit,
        mood=mood,
        max_minutes=max_minutes,
        content_type_filter=content_type,
        playable_only=playable_only,
    )


@router.post("/recommendations/feedback")
async def submit_recommendation_feedback(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, payload)
    cid = str(payload.get("content_id") or "")
    fb_type = str(payload.get("feedback_type") or "interested")
    entry = vies_ai_engine.record_recommendation_feedback(
        user_id=uid,
        content_id=cid,
        feedback_type=fb_type,
        content_type=str(payload.get("content_type") or "movie"),
        content_title=str(payload.get("content_title") or ""),
        genres=payload.get("genres"),
        reason=payload.get("reason"),
    )
    return {"ok": True, "feedback": entry}


@router.post("/mood-discovery")
async def mood_and_time_discovery(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _resolve_uid(user, payload)
    mood = str(payload.get("mood") or "Mind-Bending")
    time_budget = payload.get("max_minutes")
    if isinstance(time_budget, str):
        time_map = {"under_30m": 30, "under_1h": 60, "1_to_2h": 120, "over_2h": 240, "weekend_binge": 300}
        time_budget = time_map.get(time_budget, 120)
    return await vies_ai_engine.generate_explainable_recommendations(
        user_id=uid,
        db=db,
        limit=int(payload.get("limit") or 10),
        mood=mood,
        max_minutes=int(time_budget) if time_budget else None,
        playable_only=bool(payload.get("playable_only", False)),
    )


@router.post("/watch-planner")
async def create_watch_plan_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _resolve_uid(user, payload)
    plan = await vies_ai_engine.create_ai_watch_plan(
        user_id=uid,
        title=payload.get("title"),
        mood=str(payload.get("mood") or "Immersive"),
        days_count=int(payload.get("days_count") or 7),
        minutes_per_day=int(payload.get("minutes_per_day") or 90),
        goal=str(payload.get("goal") or "Personalized entertainment schedule"),
        enable_reminders=bool(payload.get("enable_reminders", False)),
        reminder_time_local=str(payload.get("reminder_time_local") or "20:00"),
        db=db,
    )
    return {"ok": True, "watch_plan": plan}


@router.get("/watch-planner")
async def list_user_watch_plans(
    user_id: Optional[str] = Query(None),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, {"user_id": user_id})
    store = vies_ai_engine.load_ai_store()
    plans = store.get("watch_plans", {}).get(uid, [])
    return {"user_id": uid, "watch_plans": plans}


@router.delete("/watch-planner/{plan_id}")
async def delete_watch_plan(
    plan_id: str,
    user_id: Optional[str] = Query(None),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, {"user_id": user_id})
    store = vies_ai_engine.load_ai_store()
    plans = store.get("watch_plans", {}).get(uid, [])
    store.setdefault("watch_plans", {})[uid] = [p for p in plans if p.get("id") != plan_id]
    vies_ai_engine.save_ai_store(store)
    return {"ok": True, "deleted": plan_id}


# ══════════════════════════════════════════════════════════════════════════════
# 5. AI DEEP DIVE, FACT-CHECKING & VERIFIED EXTERNAL RESOURCES (SECS 17, 18, 19)
# ══════════════════════════════════════════════════════════════════════════════

@router.post("/deep-dive")
async def content_deep_dive_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    return await vies_ai_engine.generate_content_deep_dive(
        content_id=str(payload["content_id"]) if payload.get("content_id") is not None else None,
        title=payload.get("title"),
        dimension=str(payload.get("dimension") or "story"),
        spoiler_mode=str(payload.get("spoiler_mode") or "spoiler_free"),
        language=str(payload.get("language") or "en"),
    )


@router.post("/fact-check")
async def content_fact_check_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    claim = str(payload.get("claim") or payload.get("question") or "").strip()
    if not claim:
        raise HTTPException(status_code=400, detail="Please enter a claim or historical/scientific question to verify.")
    return await vies_ai_engine.verify_content_fact_claim(
        claim_or_question=claim,
        content_id=str(payload["content_id"]) if payload.get("content_id") is not None else None,
        title=payload.get("title"),
    )


@router.post("/resources/search")
async def search_verified_external_resources(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    topic = str(payload.get("topic") or payload.get("title") or payload.get("query") or "").strip()
    if not topic:
        raise HTTPException(status_code=400, detail="Topic or title is required.")
    return await vies_ai_engine.discover_verified_external_resources(
        topic_or_title=topic,
        content_id=str(payload["content_id"]) if payload.get("content_id") is not None else None,
        category_filter=payload.get("category_filter"),
        limit=int(payload.get("limit") or 10),
    )


@router.post("/resources/save")
async def save_external_resource_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, payload)
    resource = payload.get("resource") or payload
    saved = vies_ai_engine.save_user_external_resource(
        user_id=uid,
        resource=resource,
        content_id=payload.get("content_id"),
        notes=payload.get("notes"),
    )
    return {"ok": True, "saved_resource": saved}


@router.get("/resources/saved")
async def get_saved_external_resources(
    user_id: Optional[str] = Query(None),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, {"user_id": user_id})
    store = vies_ai_engine.load_ai_store()
    return {
        "user_id": uid,
        "saved_resources": store.get("saved_resources", {}).get(uid, []),
    }


# ══════════════════════════════════════════════════════════════════════════════
# 6. RECAPS, IN-PLAYER EXPLAINER, LEARNING MODE & GROUNDED TRIVIA (SECS 20–28)
# ══════════════════════════════════════════════════════════════════════════════

@router.post("/content/recap")
async def content_recap_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    return await vies_ai_engine.generate_content_recap_or_scene_explanation(
        content_id=str(payload["content_id"]) if payload.get("content_id") is not None else None,
        title=payload.get("title"),
        mode=str(payload.get("mode") or "episode_catchup"),
        season_number=int(payload["season_number"]) if payload.get("season_number") is not None else None,
        episode_number=int(payload["episode_number"]) if payload.get("episode_number") is not None else None,
        playback_Position_seconds=int(payload["playback_position_seconds"]) if payload.get("playback_position_seconds") is not None else None,
        subtitle_snippet=payload.get("subtitle_snippet"),
        user_question=payload.get("question"),
        spoiler_mode=str(payload.get("spoiler_mode") or "up_to_current_episode"),
        language=str(payload.get("language") or "en"),
    )


@router.post("/content/explain")
async def content_scene_explain_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    return await vies_ai_engine.generate_content_recap_or_scene_explanation(
        content_id=str(payload["content_id"]) if payload.get("content_id") is not None else None,
        title=payload.get("title"),
        mode="scene_explanation",
        season_number=int(payload["season_number"]) if payload.get("season_number") is not None else None,
        episode_number=int(payload["episode_number"]) if payload.get("episode_number") is not None else None,
        playback_Position_seconds=int(payload["playback_position_seconds"]) if payload.get("playback_position_seconds") is not None else None,
        subtitle_snippet=payload.get("subtitle_snippet"),
        user_question=payload.get("question"),
        spoiler_mode=str(payload.get("spoiler_mode") or "up_to_playback_position"),
        language=str(payload.get("language") or "en"),
    )


@router.post("/learning-mode")
async def learning_mode_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    return await vies_ai_engine.generate_ai_learning_guide(
        content_id=str(payload["content_id"]) if payload.get("content_id") is not None else None,
        title=payload.get("title"),
        difficulty_level=str(payload.get("difficulty_level") or "intermediate"),
        language=str(payload.get("language") or "en"),
    )


@router.post("/trivia/generate")
async def trivia_generate_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    return await vies_ai_engine.generate_grounded_ai_trivia(
        content_id=str(payload["content_id"]) if payload.get("content_id") is not None else None,
        title=payload.get("title"),
        question_count=int(payload.get("question_count") or 5),
        difficulty=str(payload.get("difficulty") or "medium"),
    )


# ══════════════════════════════════════════════════════════════════════════════
# 7. CONSENT-BASED FRIEND COMPATIBILITY & GROUP WATCH (SECTIONS 25, 26)
# ══════════════════════════════════════════════════════════════════════════════

@router.get("/friends/compatibility")
async def get_friends_compatibility(
    user_id: Optional[str] = Query(None),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _resolve_uid(user, {"user_id": user_id})
    return await vies_ai_engine.calculate_friend_compatibility_list(uid, db=db)


@router.post("/friends/invite")
async def invite_friend_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, payload)
    target = str(payload.get("target_identifier") or payload.get("friend_name") or payload.get("email") or "").strip()
    if not target:
        raise HTTPException(status_code=400, detail="Friend username, email, or invite code is required.")
    return await vies_ai_engine.send_or_accept_friend_invite(uid, target_identifier=target, action="invite")


@router.post("/friends/respond")
async def respond_friend_invite_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, payload)
    target_id = str(payload.get("friendship_id") or payload.get("friend_id") or "")
    action = str(payload.get("action") or "accept")
    return await vies_ai_engine.send_or_accept_friend_invite(uid, target_identifier=target_id, action=action)


@router.post("/friends/group-watch")
async def group_watch_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _resolve_uid(user, payload)
    friend_ids = payload.get("friend_ids") or ["friend_amara_k", "friend_david_m"]
    return await vies_ai_engine.generate_group_watch_recommendations(
        user_id=uid,
        friend_ids=friend_ids,
        mood=payload.get("mood"),
        max_minutes=int(payload["max_minutes"]) if payload.get("max_minutes") else None,
        db=db,
    )


@router.post("/friends/watchlist")
async def create_shared_watchlist_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _resolve_uid(user, payload)
    friend_id = str(payload.get("friend_id") or "friend_amara_k")
    wl = await vies_ai_engine.create_collaborative_watchlist(
        user_id=uid,
        friend_id=friend_id,
        title=payload.get("title"),
        db=db,
    )
    return {"ok": True, "watchlist": wl}


# ══════════════════════════════════════════════════════════════════════════════
# 8. SPORTS & NEWS INTELLIGENCE, USAGE QUOTA & USER FEEDBACK (SECTIONS 30, 31)
# ══════════════════════════════════════════════════════════════════════════════

@router.post("/sports/analyze")
async def sports_intelligence_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    return await vies_ai_engine.analyze_sports_match_or_competition(
        fixture_id=int(payload["fixture_id"]) if payload.get("fixture_id") is not None else None,
        home_team=payload.get("home_team"),
        away_team=payload.get("away_team"),
        competition_name=payload.get("competition_name"),
        score_context=payload.get("score_context"),
        question=payload.get("question"),
        language=str(payload.get("language") or "en"),
    )


@router.post("/news/analyze")
async def news_intelligence_endpoint(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    return await vies_ai_engine.analyze_news_article(
        headline=str(payload.get("headline") or payload.get("title") or "Breaking News"),
        summary_or_body=str(payload.get("summary") or payload.get("body") or ""),
        category=str(payload.get("category") or "World"),
        source_name=str(payload.get("source_name") or "Verified News Desk"),
        question=payload.get("question"),
        language=str(payload.get("language") or "en"),
    )


@router.get("/usage")
async def get_user_ai_usage_status(
    feature_key: str = Query("ai_chat"),
    user_id: Optional[str] = Query(None),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    uid = _resolve_uid(user, {"user_id": user_id})
    return await vies_ai_engine.check_ai_entitlement_and_quota(uid, feature_key, db=db, user_claims=user)


@router.post("/feedback")
async def submit_ai_response_feedback(
    payload: Dict[str, Any] = Body(...),
    user: Optional[Dict[str, Any]] = Depends(get_optional_user),
):
    uid = _resolve_uid(user, payload)
    store = vies_ai_engine.load_ai_store()
    report = {
        "id": str(uuid.uuid4()),
        "user_id": uid,
        "conversation_id": payload.get("conversation_id"),
        "message_id": payload.get("message_id"),
        "feature_key": str(payload.get("feature_key") or "ai_chat"),
        "rating": str(payload.get("rating") or "helpful"),
        "issue_type": payload.get("issue_type"),
        "comment": str(payload.get("comment") or "")[:500],
        "review_status": "pending",
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    store.setdefault("feedback_reports", []).append(report)
    vies_ai_engine.save_ai_store(store)
    return {"ok": True, "feedback": report}


# ══════════════════════════════════════════════════════════════════════════════
# 9. ADMIN CMS AI CONTROL CENTER ENDPOINTS (SECTIONS 40–45)
# ══════════════════════════════════════════════════════════════════════════════

@router.get("/admin/dashboard")
async def admin_ai_dashboard(user: Dict[str, Any] = Depends(require_admin_role)):
    return await vies_ai_engine.get_admin_ai_control_center_dashboard()


@router.post("/admin/providers/test")
async def admin_test_ai_provider(user: Dict[str, Any] = Depends(require_admin_role)):
    return await vies_ai_engine.GoogleGeminiProvider.test_connection()


@router.get("/admin/providers")
async def admin_get_providers(user: Dict[str, Any] = Depends(require_admin_role)):
    store = vies_ai_engine.load_ai_store()
    return {"provider_config": store.get("provider_config", {})}


@router.put("/admin/providers")
async def admin_update_provider_config(
    payload: Dict[str, Any] = Body(...),
    user: Dict[str, Any] = Depends(require_admin_role),
):
    store = vies_ai_engine.load_ai_store()
    cfg = store.setdefault("provider_config", {})
    allowed_fields = (
        "display_name",
        "is_enabled",
        "default_chat_model",
        "lightweight_model",
        "reasoning_model",
        "embedding_model",
        "fallback_provider",
        "timeout_seconds",
        "max_retries",
        "max_output_tokens",
        "temperature",
        "daily_budget_usd",
        "monthly_budget_usd",
        "emergency_disable_all_ai",
        "global_free_ai_access",
    )
    for k in allowed_fields:
        if k in payload:
            cfg[k] = payload[k]
    cfg["updated_at"] = datetime.now(timezone.utc).isoformat()
    vies_ai_engine.save_ai_store(store)
    return {"ok": True, "provider_config": cfg}


@router.get("/admin/features")
async def admin_get_ai_features(user: Dict[str, Any] = Depends(require_admin_role)):
    store = vies_ai_engine.load_ai_store()
    return {"features": list(store.get("features", vies_ai_engine.DEFAULT_AI_FEATURES).values())}


@router.put("/admin/features")
async def admin_update_ai_feature(
    payload: Dict[str, Any] = Body(...),
    user: Dict[str, Any] = Depends(require_admin_role),
):
    fk = str(payload.get("feature_key") or "")
    if not fk:
        raise HTTPException(status_code=400, detail="feature_key is required.")
    store = vies_ai_engine.load_ai_store()
    features = store.setdefault("features", dict(vies_ai_engine.DEFAULT_AI_FEATURES))
    target = features.get(fk, {"feature_key": fk, "display_name": fk})
    for field in (
        "is_enabled",
        "free_daily_limit",
        "silver_daily_limit",
        "gold_daily_limit",
        "diamond_daily_limit",
        "preferred_tier",
        "cache_ttl_seconds",
    ):
        if field in payload:
            target[field] = payload[field]
    features[fk] = target
    vies_ai_engine.save_ai_store(store)
    return {"ok": True, "feature": target}


@router.get("/admin/knowledge")
async def admin_list_knowledge_sources(user: Dict[str, Any] = Depends(require_admin_role)):
    store = vies_ai_engine.load_ai_store()
    catalog_count = len(vies_ai_engine.get_unified_catalog_index())
    return {
        "indexed_catalog_items": catalog_count,
        "cached_insights_count": len(store.get("content_insights", {})),
        "cached_resource_topics": len(store.get("external_resources_cache", {})),
        "sources": store.get("knowledge_sources", vies_ai_engine.DEFAULT_KNOWLEDGE_SOURCES),
    }


@router.post("/admin/knowledge/reindex")
async def admin_reindex_knowledge(
    payload: Dict[str, Any] = Body(default={}),
    user: Dict[str, Any] = Depends(require_admin_role),
):
    vies_ai_engine._CATALOG_INDEX_TS = 0.0
    items = vies_ai_engine.get_unified_catalog_index()
    store = vies_ai_engine.load_ai_store()
    now_iso = datetime.now(timezone.utc).isoformat()
    for src in store.get("knowledge_sources", []):
        src["last_indexed_at"] = now_iso
        src["last_index_status"] = "healthy"
    vies_ai_engine.save_ai_store(store)
    return {
        "ok": True,
        "indexed_items": len(items),
        "reindexed_at": now_iso,
        "message": f"Successfully indexed {len(items)} catalog items and refreshed knowledge connectors.",
    }


@router.put("/admin/prompts")
async def admin_update_prompt_template(
    payload: Dict[str, Any] = Body(...),
    user: Dict[str, Any] = Depends(require_admin_role),
):
    tk = str(payload.get("template_key") or "")
    if not tk:
        raise HTTPException(status_code=400, detail="template_key is required.")
    store = vies_ai_engine.load_ai_store()
    prompts = store.setdefault("prompts", dict(vies_ai_engine.DEFAULT_PROMPT_TEMPLATES))
    existing = prompts.get(tk, {"template_key": tk, "version": 1})
    for field in ("display_name", "system_instructions", "user_prompt_template", "temperature", "max_output_tokens"):
        if field in payload:
            existing[field] = payload[field]
    existing["version"] = int(existing.get("version") or 1) + 1
    existing["updated_at"] = datetime.now(timezone.utc).isoformat()
    prompts[tk] = existing
    vies_ai_engine.save_ai_store(store)
    return {"ok": True, "prompt": existing}


@router.post("/admin/content-assist")
async def admin_content_ai_assist(
    payload: Dict[str, Any] = Body(...),
    user: Dict[str, Any] = Depends(require_admin_role),
):
    """
    AI Content Management Assistant for Admin CMS (Section 41):
    Generates synopsis, SEO tags, mood tags, content warnings, trivia, and Deep Dive draft for review.
    """
    title = str(payload.get("title") or "").strip()
    overview = str(payload.get("overview") or "").strip()
    genres = str(payload.get("genres") or "")
    if not title:
        raise HTTPException(status_code=400, detail="Title is required.")
    meta = await AIService.generate_movie_metadata(title, overview, genres)
    deep_dive = await vies_ai_engine.generate_content_deep_dive(title=title, dimension="story")
    trivia = await vies_ai_engine.generate_grounded_ai_trivia(title=title, question_count=3)
    return {
        "title": title,
        "generated_metadata": meta,
        "deep_dive_preview": deep_dive,
        "sample_trivia": trivia.get("questions", []),
        "requires_human_approval": True,
    }


# ══════════════════════════════════════════════════════════════════════════════
# 10. LEGACY BACKWARD-COMPATIBLE ENDPOINTS (WITH PROPER RBAC ON ADMIN ROUTES)
# ══════════════════════════════════════════════════════════════════════════════

@router.post("/keywords")
async def get_keywords(payload: dict = Body(...), user: dict = Depends(get_current_user)):
    title = payload.get("title", "")
    overview = payload.get("overview", "")
    keywords = await AIService.generate_keywords(title, overview)
    return {"keywords": keywords}


@router.post("/auto-tag")
async def auto_tag_content(payload: dict = Body(...), user: dict = Depends(get_current_user)):
    title = payload.get("title", "")
    overview = payload.get("overview", "")
    keywords = await AIService.generate_keywords(title, overview)
    suggested_categories = vies_ai_engine.normalize_genre_list(keywords, title, overview)
    return {
        "tags": keywords,
        "suggested_categories": suggested_categories,
    }


@router.get("/similar/{movie_id}")
async def get_similar(
    movie_id: int,
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    from app.services import recommendation_engine as rec_engine
    uid = _resolve_uid(user)
    res = await rec_engine.discover_similar_movies(movie_id, user_id=uid, db=db, limit=10)
    items = res.get("similar_movies") or []
    return {
        "seed_movie_id": movie_id,
        "seed_title": res.get("seed_title"),
        "similar_movie_ids": [it.get("id") for it in items],
        "similar_items": items,
    }


@router.post("/transcribe")
async def transcribe_audio(payload: dict = Body(...), user: dict = Depends(get_current_user)):
    audio_uri = payload.get("audio_uri", "")
    srt = await AIService.generate_subtitles(audio_uri)
    return {"srt_content": srt}


@router.post("/moderate")
async def moderate_content(payload: dict = Body(...), user: dict = Depends(get_current_user)):
    text_in = payload.get("text", "")
    is_spam = await AIService.detect_spam_comment(text_in)
    is_toxic = await AIService.detect_toxic_content(text_in)
    return {
        "spam": is_spam,
        "toxic": is_toxic,
        "safe": not is_spam and not is_toxic,
    }


@router.post("/analyze-account")
async def analyze_account(payload: dict = Body(...), user: dict = Depends(require_admin_role)):
    risk_score = await AIService.detect_fake_account(payload)
    return {"bot_probability": risk_score}


@router.get("/personalize/homepage")
async def personalize_homepage(
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    uid = str(user.get("sub") or "guest")
    recs = await vies_ai_engine.generate_explainable_recommendations(uid, db=db, limit=8)
    items = recs.get("recommendations", [])
    hero_id = items[0].get("id") if items else 27205
    return {
        "hero_recommendation": hero_id,
        "personality_type": recs.get("personality_type"),
        "custom_rows": [
            {
                "title": f"Picked for Your {recs.get('personality_type', 'Explorer')} DNA",
                "movies": [it.get("id") for it in items[:4]],
                "items": items[:4],
            },
            {
                "title": "High-Match Discovery Expansion",
                "movies": [it.get("id") for it in items[4:8]],
                "items": items[4:8],
            },
        ],
    }


@router.get("/predict/trending")
async def predict_trending(user: dict = Depends(get_current_user)):
    trending = await AIService.predict_trending_content([])
    return {"forecast": trending}


@router.get("/predict/churn/{target_user_id}")
async def predict_churn(target_user_id: str, user: dict = Depends(require_admin_role)):
    prob = await AIService.predict_churn(target_user_id)
    return {"churn_probability": prob}
