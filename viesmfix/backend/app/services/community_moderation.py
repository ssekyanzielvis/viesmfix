"""
ViesMFlix Community Trust, Anti-Spam & Harassment Moderation Engine.
Enforces:
  - Sliding-window rate limiting per user to stop flood spam
  - Duplicate-post detection
  - Harassment, hate-speech, profanity, scam/phishing URL, and excessive-caps heuristics
  - Account-level restriction enforcement (profiles.preferences.restrictions.can_comment)
"""

from __future__ import annotations

import re
import time
from collections import deque
from dataclasses import dataclass
from typing import Deque, Dict, List, Optional

from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession


# Sliding-window in-memory rate tracker: user_id -> timestamps of recent posts
_POST_TIMESTAMPS: Dict[str, Deque[float]] = {}
_LAST_POST_FINGERPRINT: Dict[str, tuple[str, float]] = {}

_MAX_POSTS_PER_MINUTE = 8
_DUPLICATE_WINDOW_SECONDS = 45.0

# High-severity harassment / hate / abuse terms -> immediate block
_BLOCK_PATTERNS: List[re.Pattern[str]] = [
    re.compile(r"\b(kill\s+yourself|kys|go\s+die|i\s+will\s+kill\s+you)\b", re.IGNORECASE),
    re.compile(r"\b(rape\s+you|terrorist\s+scum)\b", re.IGNORECASE),
    re.compile(r"(free\s+bitcoin|crypto\s+airdrop|whatsapp\s+\+?\d{8,}|telegram\s+@\w+\s+profit|click\s+here\s+to\s+win)", re.IGNORECASE),
]

# Medium-severity abuse / spam heuristics -> queue for moderator review (pending_review)
_FLAG_PATTERNS: List[re.Pattern[str]] = [
    re.compile(r"\b(idiot|moron|stupid\s+bitch|shut\s+the\s+fuck\s+up|motherfucker|asshole|slut|whore)\b", re.IGNORECASE),
    re.compile(r"(https?://\S+.*https?://\S+)", re.IGNORECASE),  # Multiple external links in one post
    re.compile(r"(.)\1{9,}"),  # 10+ repeated characters spam (e.g. aaaaaaaaaaa)
]


@dataclass
class ModerationVerdict:
    action: str  # "allow" | "flag" | "block"
    status: str  # "visible" | "pending_review" | "blocked"
    reason: Optional[str] = None
    severity: str = "none"  # "none" | "medium" | "high"


def evaluate_community_text(
    text_content: str,
    user_id: Optional[str] = None,
    *,
    enforce_rate_limit: bool = True,
) -> ModerationVerdict:
    """
    Evaluates user-submitted text (review, discussion, reply, collection, recommendation)
    for spam, harassment, phishing, and abuse.
    """
    cleaned = (text_content or "").strip()
    if not cleaned:
        return ModerationVerdict(action="block", status="blocked", reason="Content cannot be empty.", severity="high")

    now = time.monotonic()
    if enforce_rate_limit and user_id:
        bucket = _POST_TIMESTAMPS.setdefault(user_id, deque())
        while bucket and (now - bucket[0]) > 60.0:
            bucket.popleft()
        if len(bucket) >= _MAX_POSTS_PER_MINUTE:
            return ModerationVerdict(
                action="block",
                status="blocked",
                reason="You are posting too quickly. Please wait a minute before posting again.",
                severity="high",
            )

        fingerprint = re.sub(r"\s+", " ", cleaned.lower())[:240]
        last = _LAST_POST_FINGERPRINT.get(user_id)
        if last and last[0] == fingerprint and (now - last[1]) < _DUPLICATE_WINDOW_SECONDS:
            return ModerationVerdict(
                action="block",
                status="blocked",
                reason="Duplicate post detected. Please avoid repeating the same message.",
                severity="high",
            )
        bucket.append(now)
        _LAST_POST_FINGERPRINT[user_id] = (fingerprint, now)

    for pat in _BLOCK_PATTERNS:
        if pat.search(cleaned):
            return ModerationVerdict(
                action="block",
                status="blocked",
                reason="Blocked by community safety policy (harassment, threats, or scam spam).",
                severity="high",
            )

    for pat in _FLAG_PATTERNS:
        if pat.search(cleaned):
            return ModerationVerdict(
                action="flag",
                status="pending_review",
                reason="Auto-flagged for moderator review (potential abusive language or link spam).",
                severity="medium",
            )

    # Excessive all-caps shouting on longer posts
    letters = [ch for ch in cleaned if ch.isalpha()]
    if len(letters) >= 30:
        upper_ratio = sum(1 for ch in letters if ch.isupper()) / len(letters)
        if upper_ratio >= 0.85:
            return ModerationVerdict(
                action="flag",
                status="pending_review",
                reason="Auto-flagged for excessive all-caps spam.",
                severity="medium",
            )

    return ModerationVerdict(action="allow", status="visible", reason=None, severity="none")


async def check_user_can_post(db: AsyncSession, user_id: str) -> tuple[bool, Optional[str]]:
    """
    Verifies the user's account is not suspended/banned and does not have
    `restrictions.can_comment == false` configured by an administrator.
    """
    try:
        res = await db.execute(
            text("SELECT status, preferences FROM public.profiles WHERE id = CAST(:uid AS uuid) LIMIT 1"),
            {"uid": user_id},
        )
        row = res.first()
        if not row:
            return True, None
        acct_status = str(row[0] or "active").lower()
        if acct_status in ("suspended", "banned"):
            return False, f"Your account is currently {acct_status} and cannot post to the community."
        prefs = row[1] if isinstance(row[1], dict) else {}
        restrictions = prefs.get("restrictions") if isinstance(prefs.get("restrictions"), dict) else {}
        if restrictions.get("can_comment") is False:
            return False, "Community posting is currently restricted on your account."
    except Exception:
        try:
            await db.rollback()
        except Exception:
            pass
    return True, None
