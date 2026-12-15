"""
ViesMFlix Centralized Entitlement, Access Precedence, Device, Concurrent Stream & Download Engine.
Enforces package entitlements server-side across paid subscriptions, complimentary grants,
access groups, watch-hour rewards, and global free-access mode.
"""

from __future__ import annotations

import json
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional

from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.services.pricing_service import get_all_plans_with_pricing


TIER_RANK: Dict[str, int] = {
    "FREE": 0,
    "NONE": 0,
    "SILVER": 1,
    "GOLD": 2,
    "DIAMOND": 3,
    "FAMILY": 4,
}

QUALITY_RANK: Dict[str, int] = {
    "none": 0,
    "480p": 1,
    "720p": 2,
    "1080p": 3,
    "4K": 4,
    "4k": 4,
}

FREE_ENTITLEMENTS: Dict[str, Any] = {
    "can_watch_limited_catalog": True,
    "can_watch_standard_movies": False,
    "can_watch_premium_movies": False,
    "can_watch_standard_series": False,
    "can_watch_premium_series": False,
    "can_watch_live_sports": False,
    "can_watch_premium_sports": False,
    "can_download": False,
    "can_use_advanced_ai": False,
    "can_use_movie_dna": False,
    "can_access_early_releases": False,
    "can_manage_household_profiles": False,
    "ads_enabled": True,
    "support_priority": "standard",
    "max_stream_quality": "480p",
    "max_concurrent_streams": 1,
    "max_registered_devices": 1,
    "max_profiles": 1,
    "max_active_downloads": 0,
    "max_download_quality": "none",
}


def has_entitlement_capability(entitlements: Dict[str, Any], capability: str) -> bool:
    """
    Decoupled entitlement capability check.
    Feature gates call this using capability keys (e.g., 'can_download',
    'can_watch_premium_movies', 'can_manage_household_profiles', 'ad_free')
    instead of checking package names like 'GOLD' or 'FAMILY'.
    """
    if not isinstance(entitlements, dict):
        return False
    cap = capability.strip().lower()
    if cap == "ad_free":
        return not bool(entitlements.get("ads_enabled", True))
    if cap == "multiple_profiles":
        return int(entitlements.get("max_profiles", 1) or 1) > 1 or bool(
            entitlements.get("can_manage_household_profiles", False)
        )
    if cap in entitlements:
        val = entitlements[cap]
        if isinstance(val, bool):
            return val
        if isinstance(val, (int, float)):
            return val > 0
        return bool(val)
    return False


def cap_quality(requested_quality: str, max_allowed_quality: str) -> str:
    req_rank = QUALITY_RANK.get(requested_quality, 2)
    max_rank = QUALITY_RANK.get(max_allowed_quality, 2)
    effective_rank = min(req_rank, max_rank)
    for label, r in (("4K", 4), ("1080p", 3), ("720p", 2), ("480p", 1)):
        if r == effective_rank:
            return label
    return "720p"


def merge_entitlement_dicts(base: Dict[str, Any], override: Dict[str, Any]) -> Dict[str, Any]:
    """
    Merges two entitlement dicts, keeping the higher privilege for every capability
    so that combining multiple access sources never downgrades a subscriber.
    """
    if not override:
        return dict(base)
    merged = dict(base)
    bool_keys = (
        "can_watch_limited_catalog",
        "can_watch_standard_movies",
        "can_watch_premium_movies",
        "can_watch_standard_series",
        "can_watch_premium_series",
        "can_watch_live_sports",
        "can_watch_premium_sports",
        "can_download",
        "can_use_advanced_ai",
        "can_use_movie_dna",
        "can_access_early_releases",
        "can_manage_household_profiles",
    )
    for k in bool_keys:
        if k in override:
            merged[k] = bool(merged.get(k, False)) or bool(override.get(k, False))

    if "ads_enabled" in override:
        # Ad-free (False) is higher privilege than ads_enabled (True)
        merged["ads_enabled"] = bool(merged.get("ads_enabled", True)) and bool(override.get("ads_enabled", True))

    int_keys = (
        "max_concurrent_streams",
        "max_registered_devices",
        "max_profiles",
        "max_active_downloads",
    )
    for k in int_keys:
        if k in override and override[k] is not None:
            merged[k] = max(int(merged.get(k, 0)), int(override[k]))

    for q_key in ("max_stream_quality", "max_download_quality"):
        if q_key in override and override[q_key]:
            cur_q = str(merged.get(q_key, "none"))
            new_q = str(override[q_key])
            if QUALITY_RANK.get(new_q, 0) > QUALITY_RANK.get(cur_q, 0):
                merged[q_key] = new_q

    priority_rank = {"standard": 1, "priority": 2, "vip": 3}
    if "support_priority" in override and override["support_priority"]:
        cur_p = str(merged.get("support_priority", "standard"))
        new_p = str(override["support_priority"])
        if priority_rank.get(new_p, 1) > priority_rank.get(cur_p, 1):
            merged["support_priority"] = new_p

    return merged


async def resolve_user_entitlements(
    db: AsyncSession,
    user_id: Optional[str],
) -> Dict[str, Any]:
    """
    Evaluates all active entitlement sources for `user_id` and returns the authoritative
    effective tier, active sources, subscription details, and merged entitlements.
    """
    now = datetime.now(timezone.utc)
    catalog = await get_all_plans_with_pricing(db, display_currency="UGX", include_inactive=True)
    plan_by_code: Dict[str, Dict[str, Any]] = {
        p["code"].upper(): p for p in catalog["plans"]
    }
    plan_by_id: Dict[int, Dict[str, Any]] = {
        int(p["tier_id"]): p for p in catalog["plans"]
    }

    effective_tier = "FREE"
    effective_entitlements = dict(FREE_ENTITLEMENTS)
    access_sources: List[Dict[str, Any]] = []
    active_subscription: Optional[Dict[str, Any]] = None
    global_free_mode_info: Dict[str, Any] = {"enabled": False}

    # 1. Check Global Free-Access Policy
    try:
        pol_res = await db.execute(
            text(
                """
                SELECT free_access_enabled, effective_tier_code, allowed_features,
                       eligible_user_segment, starts_at, ends_at, pause_new_billing,
                       banner_message, reason
                FROM public.global_access_policies
                WHERE id = 1
                """
            )
        )
        pol = pol_res.first()
        if pol:
            is_enabled = bool(pol[0])
            p_start = pol[4]
            p_end = pol[5]
            in_window = (p_start is None or p_start <= now) and (p_end is None or p_end > now)
            segment = str(pol[3] or "all_authenticated")
            pol_tier = str(pol[1] or "GOLD").upper()
            global_free_mode_info = {
                "enabled": is_enabled and in_window,
                "effective_tier_code": pol_tier,
                "eligible_user_segment": segment,
                "starts_at": p_start.isoformat() if p_start else None,
                "ends_at": p_end.isoformat() if p_end else None,
                "pause_new_billing": bool(pol[6]),
                "banner_message": pol[7],
                "reason": pol[8],
            }
            user_eligible = (segment == "everyone") or (user_id and user_id != "guest")
            if is_enabled and in_window and user_eligible:
                pol_plan = plan_by_code.get(pol_tier)
                pol_ent = pol_plan["entitlements"] if pol_plan else dict(FREE_ENTITLEMENTS)
                custom_feat = pol[2] if isinstance(pol[2], dict) else {}
                pol_ent = merge_entitlement_dicts(pol_ent, custom_feat)
                if TIER_RANK.get(pol_tier, 0) > TIER_RANK.get(effective_tier, 0):
                    effective_tier = pol_tier
                effective_entitlements = merge_entitlement_dicts(effective_entitlements, pol_ent)
                access_sources.append(
                    {
                        "source_type": "global_free_access",
                        "tier_code": pol_tier,
                        "label": pol[7] or "Platform-Wide Free Access Mode",
                        "expires_at": p_end.isoformat() if p_end else None,
                    }
                )
    except Exception:
        pass

    if not user_id or user_id == "guest":
        return {
            "user_id": user_id,
            "has_active_access": effective_tier != "FREE",
            "effective_tier": effective_tier,
            "primary_source": access_sources[0]["source_type"] if access_sources else "none",
            "access_sources": access_sources,
            "subscription": None,
            "global_free_access": global_free_mode_info,
            "entitlements": effective_entitlements,
        }

    # 2. Check Paid User Subscriptions
    try:
        sub_res = await db.execute(
            text(
                """
                SELECT us.id, us.tier_id, us.plan_code, us.status, us.billing_period,
                       us.currency, us.unit_price, us.discount_amount, us.final_amount,
                       us.starts_at, us.ends_at, us.grace_ends_at, us.payment_method,
                       us.payment_method_type, us.provider, us.payment_ref, us.auto_renew,
                       us.cancel_at_period_end, us.cancelled_at, us.cancellation_reason,
                       st.code AS joined_code, st.name AS joined_name
                FROM public.user_subscriptions us
                LEFT JOIN public.subscription_tiers st ON st.id = us.tier_id
                WHERE us.user_id::text = :uid
                ORDER BY
                  CASE WHEN us.status IN ('active', 'trial', 'cancelled_at_period_end', 'grace_period') THEN 0 ELSE 1 END,
                  us.ends_at DESC NULLS LAST,
                  us.id DESC
                LIMIT 1
                """
            ),
            {"uid": str(user_id)},
        )
        sub_row = sub_res.first()
        if sub_row:
            (
                sub_id,
                tier_id,
                plan_code,
                status_str,
                billing_period,
                currency,
                unit_price,
                discount_amount,
                final_amount,
                starts_at,
                ends_at,
                grace_ends_at,
                payment_method,
                payment_method_type,
                provider,
                payment_ref,
                auto_renew,
                cancel_at_period_end,
                cancelled_at,
                cancellation_reason,
                joined_code,
                joined_name,
            ) = sub_row

            resolved_code = str(plan_code or joined_code or "SILVER").upper()
            if resolved_code not in ("SILVER", "GOLD", "DIAMOND"):
                # Map legacy tier names cleanly
                if "DIAMOND" in resolved_code or "VIP" in resolved_code or "4K" in resolved_code or "PREMIUM" in resolved_code:
                    resolved_code = "DIAMOND"
                elif "GOLD" in resolved_code or "STANDARD" in resolved_code:
                    resolved_code = "GOLD"
                else:
                    resolved_code = "SILVER"

            matched_plan = (
                plan_by_id.get(int(tier_id))
                if tier_id and int(tier_id) in plan_by_id
                else plan_by_code.get(resolved_code)
            )
            plan_name = matched_plan["name"] if matched_plan else (joined_name or resolved_code.capitalize())

            # Check if subscription is currently within valid entitlement window
            is_entitled = False
            effective_status = str(status_str or "expired")
            if effective_status in ("active", "trial", "cancelled_at_period_end"):
                if ends_at is None or ends_at > now:
                    is_entitled = True
                elif grace_ends_at and grace_ends_at > now:
                    is_entitled = True
                    effective_status = "grace_period"
                else:
                    effective_status = "expired"
            elif effective_status == "grace_period":
                if grace_ends_at and grace_ends_at > now:
                    is_entitled = True
                else:
                    effective_status = "expired"

            days_remaining = 0
            if ends_at and ends_at > now:
                days_remaining = max(0, int((ends_at - now).total_seconds() // 86400))

            display_amount = float(final_amount or unit_price or (matched_plan["price"] if matched_plan else 0))

            active_subscription = {
                "id": int(sub_id),
                "tier_id": str(tier_id) if tier_id else (str(matched_plan["tier_id"]) if matched_plan else None),
                "plan_code": resolved_code,
                "plan_name": plan_name,
                "status": effective_status,
                "is_active": is_entitled,
                "billing_period": str(billing_period or "monthly"),
                "currency": str(currency or "UGX"),
                "unit_price": str(unit_price or display_amount),
                "discount_amount": str(discount_amount or "0.00"),
                "final_amount": str(final_amount or display_amount),
                "amount": display_amount,
                "starts_at": starts_at.isoformat() if starts_at else None,
                "ends_at": ends_at.isoformat() if ends_at else None,
                "grace_ends_at": grace_ends_at.isoformat() if grace_ends_at else None,
                "days_remaining": days_remaining,
                "payment_method": payment_method_type or payment_method or "flutterwave",
                "provider": provider or payment_method or "flutterwave",
                "provider_reference": payment_ref,
                "auto_renew": bool(auto_renew) and not bool(cancel_at_period_end),
                "cancel_at_period_end": bool(cancel_at_period_end) or effective_status == "cancelled_at_period_end",
                "cancelled_at": cancelled_at.isoformat() if cancelled_at else None,
                "cancellation_reason": cancellation_reason,
            }

            if is_entitled:
                plan_ent = matched_plan["entitlements"] if matched_plan else dict(FREE_ENTITLEMENTS)
                if TIER_RANK.get(resolved_code, 0) > TIER_RANK.get(effective_tier, 0):
                    effective_tier = resolved_code
                effective_entitlements = merge_entitlement_dicts(effective_entitlements, plan_ent)
                access_sources.insert(
                    0,
                    {
                        "source_type": "paid_subscription",
                        "subscription_id": int(sub_id),
                        "tier_code": resolved_code,
                        "billing_period": str(billing_period or "monthly"),
                        "status": effective_status,
                        "label": f"{plan_name} ({str(billing_period or 'monthly').capitalize()})",
                        "expires_at": ends_at.isoformat() if ends_at else None,
                    },
                )
    except Exception:
        pass

    # 3. Check Individual Complimentary Access Grants
    try:
        grant_res = await db.execute(
            text(
                """
                SELECT id, tier_code, grant_type, custom_entitlements, starts_at, expires_at, reason
                FROM public.complimentary_access_grants
                WHERE user_id::text = :uid
                  AND is_active = TRUE
                  AND revoked_at IS NULL
                  AND (starts_at IS NULL OR starts_at <= NOW())
                  AND (expires_at IS NULL OR expires_at > NOW())
                ORDER BY created_at DESC
                """
            ),
            {"uid": str(user_id)},
        )
        for g_row in grant_res.fetchall():
            g_tier = str(g_row[1] or "DIAMOND").upper()
            g_plan = plan_by_code.get(g_tier)
            g_ent = g_plan["entitlements"] if g_plan else dict(FREE_ENTITLEMENTS)
            custom_ent = g_row[3] if isinstance(g_row[3], dict) else {}
            g_ent = merge_entitlement_dicts(g_ent, custom_ent)

            if TIER_RANK.get(g_tier, 0) > TIER_RANK.get(effective_tier, 0):
                effective_tier = g_tier
            effective_entitlements = merge_entitlement_dicts(effective_entitlements, g_ent)
            access_sources.append(
                {
                    "source_type": "complimentary_grant",
                    "grant_id": str(g_row[0]),
                    "grant_type": str(g_row[2]),
                    "tier_code": g_tier,
                    "label": f"Complimentary {g_tier.capitalize()} Access ({g_row[6]})",
                    "expires_at": g_row[5].isoformat() if g_row[5] else None,
                }
            )
    except Exception:
        pass

    # 4. Check Group-Based Access Memberships
    try:
        grp_res = await db.execute(
            text(
                """
                SELECT ag.id, ag.name, ag.slug, ag.tier_code, ag.custom_entitlements,
                       COALESCE(gm.expires_at, ag.expires_at) AS effective_expires
                FROM public.group_memberships gm
                JOIN public.access_groups ag ON ag.id = gm.group_id
                WHERE gm.user_id::text = :uid
                  AND gm.is_active = TRUE
                  AND gm.revoked_at IS NULL
                  AND ag.is_active = TRUE
                  AND (gm.expires_at IS NULL OR gm.expires_at > NOW())
                  AND (ag.expires_at IS NULL OR ag.expires_at > NOW())
                """
            ),
            {"uid": str(user_id)},
        )
        for gr in grp_res.fetchall():
            grp_tier = str(gr[3] or "GOLD").upper()
            grp_plan = plan_by_code.get(grp_tier)
            grp_ent = grp_plan["entitlements"] if grp_plan else dict(FREE_ENTITLEMENTS)
            custom_ent = gr[4] if isinstance(gr[4], dict) else {}
            grp_ent = merge_entitlement_dicts(grp_ent, custom_ent)

            if TIER_RANK.get(grp_tier, 0) > TIER_RANK.get(effective_tier, 0):
                effective_tier = grp_tier
            effective_entitlements = merge_entitlement_dicts(effective_entitlements, grp_ent)
            access_sources.append(
                {
                    "source_type": "access_group",
                    "group_id": str(gr[0]),
                    "group_name": str(gr[1]),
                    "group_slug": str(gr[2]),
                    "tier_code": grp_tier,
                    "label": f"{gr[1]} ({grp_tier.capitalize()})",
                    "expires_at": gr[5].isoformat() if gr[5] else None,
                }
            )
    except Exception:
        pass

    # 5. Count user's current active devices, streams, and downloads
    device_count = 0
    active_streams_count = 0
    active_downloads_count = 0
    try:
        dev_res = await db.execute(
            text(
                "SELECT COUNT(*) FROM public.registered_devices WHERE user_id::text = :uid AND is_revoked = FALSE"
            ),
            {"uid": str(user_id)},
        )
        device_count = int(dev_res.scalar() or 0)

        str_res = await db.execute(
            text(
                "SELECT COUNT(*) FROM public.playback_sessions WHERE user_id::text = :uid AND is_active = TRUE AND expires_at > NOW()"
            ),
            {"uid": str(user_id)},
        )
        active_streams_count = int(str_res.scalar() or 0)

        dl_res = await db.execute(
            text(
                """
                SELECT COUNT(*) FROM public.download_records
                WHERE user_id::text = :uid
                  AND status IN ('authorized', 'downloading', 'paused', 'completed')
                  AND expires_at > NOW()
                """
            ),
            {"uid": str(user_id)},
        )
        active_downloads_count = int(dl_res.scalar() or 0)
    except Exception:
        pass

    return {
        "user_id": str(user_id),
        "has_active_access": effective_tier != "FREE",
        "effective_tier": effective_tier,
        "primary_source": access_sources[0]["source_type"] if access_sources else "none",
        "access_sources": access_sources,
        "subscription": active_subscription,
        "global_free_access": global_free_mode_info,
        "entitlements": effective_entitlements,
        "usage": {
            "registered_devices_count": device_count,
            "max_registered_devices": effective_entitlements["max_registered_devices"],
            "active_concurrent_streams": active_streams_count,
            "max_concurrent_streams": effective_entitlements["max_concurrent_streams"],
            "active_downloads_count": active_downloads_count,
            "max_active_downloads": effective_entitlements["max_active_downloads"],
        },
    }


async def verify_content_access(
    db: AsyncSession,
    user_id: Optional[str],
    content_type: str = "movie",
    content_id: str = "0",
) -> Dict[str, Any]:
    """
    Determines whether the user can play the requested movie, series, episode, or live sport event.
    Enforces content access_tier ('free', 'silver', 'gold', 'diamond', 'ppv', 'promotional', 'restricted')
    and Episode -> Series inheritance.
    """
    ent_state = await resolve_user_entitlements(db, user_id)
    user_tier = ent_state["effective_tier"]
    ent = ent_state["entitlements"]

    required_tier = "SILVER"
    ctype = content_type.lower().strip()

    try:
        if ctype == "movie" and str(content_id).isdigit():
            res = await db.execute(
                text("SELECT COALESCE(access_tier, 'silver') FROM public.movies WHERE id = :mid"),
                {"mid": int(content_id)},
            )
            row = res.first()
            if row and row[0]:
                required_tier = str(row[0]).upper()
        elif ctype in ("tv_series", "series") and str(content_id).isdigit():
            res = await db.execute(
                text("SELECT COALESCE(access_tier, 'silver') FROM public.tv_series WHERE id = :sid"),
                {"sid": int(content_id)},
            )
            row = res.first()
            if row and row[0]:
                required_tier = str(row[0]).upper()
        elif ctype == "episode" and str(content_id).isdigit():
            res = await db.execute(
                text(
                    """
                    SELECT COALESCE(e.access_tier, s.access_tier, 'silver')
                    FROM public.episodes e
                    LEFT JOIN public.tv_series s ON s.id = e.series_id
                    WHERE e.id = :eid
                    """
                ),
                {"eid": int(content_id)},
            )
            row = res.first()
            if row and row[0]:
                required_tier = str(row[0]).upper()
        elif ctype in ("live_stream", "sport", "sports"):
            res = await db.execute(
                text("SELECT COALESCE(access_tier, 'silver') FROM public.live_streams WHERE id::text = :lid"),
                {"lid": str(content_id)},
            )
            row = res.first()
            if row and row[0]:
                required_tier = str(row[0]).upper()
    except Exception:
        pass

    if required_tier == "FREE":
        return {
            "allowed": True,
            "required_tier": "FREE",
            "user_effective_tier": user_tier,
            "max_stream_quality": ent["max_stream_quality"],
            "reason": "Free content",
        }

    if required_tier == "RESTRICTED":
        return {
            "allowed": False,
            "required_tier": "RESTRICTED",
            "user_effective_tier": user_tier,
            "max_stream_quality": ent["max_stream_quality"],
            "reason": "This title is currently restricted by the administrator.",
        }

    if required_tier == "PPV":
        # Check PPV event & purchase
        if user_id and user_id != "guest":
            ppv_res = await db.execute(
                text(
                    """
                    SELECT e.id, e.included_in_diamond, p.id AS purchase_id
                    FROM public.pay_per_view_events e
                    LEFT JOIN public.pay_per_view_purchases p
                      ON p.ppv_event_id = e.id
                      AND p.user_id::text = :uid
                      AND p.status = 'active'
                      AND p.expires_at > NOW()
                    WHERE e.content_type = :ctype AND e.content_id = :cid AND e.is_active = TRUE
                    LIMIT 1
                    """
                ),
                {"uid": str(user_id), "ctype": ctype, "cid": str(content_id)},
            )
            ppv_row = ppv_res.first()
            if ppv_row:
                if ppv_row[2] is not None or (bool(ppv_row[1]) and user_tier == "DIAMOND"):
                    return {
                        "allowed": True,
                        "required_tier": "PPV",
                        "user_effective_tier": user_tier,
                        "max_stream_quality": ent["max_stream_quality"],
                        "reason": "Pay-Per-View access verified",
                    }
        return {
            "allowed": False,
            "required_tier": "PPV",
            "user_effective_tier": user_tier,
            "max_stream_quality": ent["max_stream_quality"],
            "reason": "This event requires a Pay-Per-View ticket.",
        }

    req_rank = TIER_RANK.get(required_tier, 1)
    usr_rank = TIER_RANK.get(user_tier, 0)
    allowed = usr_rank >= req_rank

    return {
        "allowed": allowed,
        "required_tier": required_tier,
        "user_effective_tier": user_tier,
        "max_stream_quality": ent["max_stream_quality"],
        "reason": "Access granted" if allowed else f"Requires {required_tier} subscription or higher",
    }


async def register_or_touch_device(
    db: AsyncSession,
    user_id: str,
    device_key: str,
    device_name: str = "ViesMFlix Device",
    device_type: str = "mobile",
    platform: str = "Android",
    app_version: Optional[str] = None,
    last_ip: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Registers a user's device or refreshes its activity timestamp, strictly enforcing
    the package's `max_registered_devices` limit (Silver=2, Gold=4, Diamond=8).
    """
    ent_state = await resolve_user_entitlements(db, user_id)
    max_devices = int(ent_state["entitlements"]["max_registered_devices"])

    clean_type = device_type.lower().strip()
    if clean_type not in ("mobile", "tablet", "tv", "web", "desktop"):
        clean_type = "mobile"

    existing_res = await db.execute(
        text(
            """
            SELECT id, is_revoked FROM public.registered_devices
            WHERE user_id::text = :uid AND device_key = :dkey
            LIMIT 1
            """
        ),
        {"uid": str(user_id), "dkey": device_key},
    )
    existing = existing_res.first()

    if existing and not bool(existing[1]):
        await db.execute(
            text(
                """
                UPDATE public.registered_devices
                SET device_name = :dname,
                    platform = :plat,
                    app_version = COALESCE(:aver, app_version),
                    last_ip = COALESCE(:ip, last_ip),
                    last_active_at = NOW()
                WHERE id = :did
                """
            ),
            {
                "dname": device_name,
                "plat": platform,
                "aver": app_version,
                "ip": last_ip,
                "did": existing[0],
            },
        )
        await db.commit()
        return {
            "device_id": str(existing[0]),
            "device_key": device_key,
            "max_registered_devices": max_devices,
            "status": "active",
        }

    count_res = await db.execute(
        text(
            """
            SELECT COUNT(*) FROM public.registered_devices
            WHERE user_id::text = :uid AND is_revoked = FALSE
            """
        ),
        {"uid": str(user_id)},
    )
    active_count = int(count_res.scalar() or 0)
    if active_count >= max_devices:
        raise PermissionError(
            f"Device limit reached ({active_count}/{max_devices} devices on your {ent_state['effective_tier']} plan). "
            f"Remove an existing device in Manage Billing or upgrade your package."
        )

    if existing and bool(existing[1]):
        await db.execute(
            text(
                """
                UPDATE public.registered_devices
                SET is_revoked = FALSE,
                    device_name = :dname,
                    device_type = :dtype,
                    platform = :plat,
                    app_version = :aver,
                    last_ip = :ip,
                    last_active_at = NOW()
                WHERE id = :did
                """
            ),
            {
                "dname": device_name,
                "dtype": clean_type,
                "plat": platform,
                "aver": app_version,
                "ip": last_ip,
                "did": existing[0],
            },
        )
        await db.commit()
        return {
            "device_id": str(existing[0]),
            "device_key": device_key,
            "max_registered_devices": max_devices,
            "status": "reactivated",
        }

    ins_res = await db.execute(
        text(
            """
            INSERT INTO public.registered_devices (
                user_id, device_key, device_name, device_type, platform, app_version, last_ip
            )
            VALUES (CAST(:uid AS UUID), :dkey, :dname, :dtype, :plat, :aver, :ip)
            RETURNING id
            """
        ),
        {
            "uid": str(user_id),
            "dkey": device_key,
            "dname": device_name,
            "dtype": clean_type,
            "plat": platform,
            "aver": app_version,
            "ip": last_ip,
        },
    )
    dev_id = ins_res.scalar()
    await db.commit()
    return {
        "device_id": str(dev_id),
        "device_key": device_key,
        "max_registered_devices": max_devices,
        "status": "registered",
    }


async def authorize_playback_lease(
    db: AsyncSession,
    user_id: str,
    content_type: str,
    content_id: str,
    device_key: str,
    device_name: str = "ViesMFlix Player",
    device_type: str = "mobile",
    platform: str = "Android",
    requested_quality: str = "1080p",
    client_ip: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Authorizes playback by verifying:
      1. Content access tier vs user's effective package tier
      2. Registered device limit (max_registered_devices)
      3. Concurrent active playback leases (max_concurrent_streams)
      4. Maximum stream resolution (max_stream_quality)
    """
    access_check = await verify_content_access(db, user_id, content_type, content_id)
    if not access_check["allowed"]:
        raise PermissionError(access_check["reason"])

    dev_info = await register_or_touch_device(
        db=db,
        user_id=user_id,
        device_key=device_key,
        device_name=device_name,
        device_type=device_type,
        platform=platform,
        last_ip=client_ip,
    )

    ent_state = await resolve_user_entitlements(db, user_id)
    ent = ent_state["entitlements"]
    max_streams = int(ent["max_concurrent_streams"])
    granted_quality = cap_quality(requested_quality, str(ent["max_stream_quality"]))

    # Expire stale leases older than 2 minutes without heartbeat
    await db.execute(
        text(
            """
            UPDATE public.playback_sessions
            SET is_active = FALSE
            WHERE user_id::text = :uid AND is_active = TRUE AND expires_at <= NOW()
            """
        ),
        {"uid": str(user_id)},
    )

    # Check active concurrent streams on other devices
    active_other_res = await db.execute(
        text(
            """
            SELECT COUNT(*) FROM public.playback_sessions
            WHERE user_id::text = :uid
              AND is_active = TRUE
              AND expires_at > NOW()
              AND COALESCE(device_key, '') != :dkey
            """
        ),
        {"uid": str(user_id), "dkey": device_key},
    )
    other_streams = int(active_other_res.scalar() or 0)
    if other_streams >= max_streams:
        await db.commit()
        raise PermissionError(
            f"Concurrent stream limit reached ({other_streams}/{max_streams} active streams on your {ent_state['effective_tier']} plan). "
            f"Stop playback on another screen or upgrade to increase concurrent streams."
        )

    # Close any previous session on the SAME device_key before issuing the fresh lease
    await db.execute(
        text(
            """
            UPDATE public.playback_sessions
            SET is_active = FALSE
            WHERE user_id::text = :uid AND device_key = :dkey AND is_active = TRUE
            """
        ),
        {"uid": str(user_id), "dkey": device_key},
    )

    lease_res = await db.execute(
        text(
            """
            INSERT INTO public.playback_sessions (
                user_id, device_id, device_key, content_type, content_id,
                granted_quality, started_at, last_heartbeat_at, expires_at, is_active
            )
            VALUES (
                CAST(:uid AS UUID), CAST(:did AS UUID), :dkey, :ctype, :cid,
                :qual, NOW(), NOW(), NOW() + INTERVAL '2 minutes', TRUE
            )
            RETURNING session_id, expires_at
            """
        ),
        {
            "uid": str(user_id),
            "did": dev_info["device_id"],
            "dkey": device_key,
            "ctype": content_type,
            "cid": str(content_id),
            "qual": granted_quality,
        },
    )
    lease_row = lease_res.first()
    await db.commit()

    return {
        "authorized": True,
        "session_id": str(lease_row[0]) if lease_row else "",
        "expires_at": lease_row[1].isoformat() if lease_row and lease_row[1] else None,
        "heartbeat_interval_seconds": 45,
        "effective_tier": ent_state["effective_tier"],
        "granted_quality": granted_quality,
        "max_stream_quality": ent["max_stream_quality"],
        "ads_enabled": ent["ads_enabled"],
        "device_id": dev_info["device_id"],
        "concurrent_streams_in_use": other_streams + 1,
        "max_concurrent_streams": max_streams,
    }
