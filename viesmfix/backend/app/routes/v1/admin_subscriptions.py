"""
ViesMFlix Admin CMS — Subscription, Pricing, Entitlement, Access Control & Revenue Analytics Router.
Mounted at /api/v1/admin/subscriptions (and /api/v1/admin/monetization).
"""

from __future__ import annotations

import json
import logging
from datetime import datetime, timedelta, timezone
from decimal import Decimal
from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Body, Depends, HTTPException, Query, Request
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.security import RoleChecker, get_current_user
from app.routes.v1.admin import write_audit_log
from app.services.payment_providers import fulfill_verified_payment
from app.services.pricing_service import (
    format_currency,
    get_all_plans_with_pricing,
    load_billing_rules_config,
    round_currency,
    to_decimal,
)

logger = logging.getLogger("AdminSubscriptionsAPI")

router = APIRouter()

ADMIN_ROLES = ["super_admin", "admin", "finance_admin", "finance_manager", "support_agent"]


# ── Request Models ───────────────────────────────────────────────────────────


class PlanCreatePayload(BaseModel):
    code: str = Field(..., min_length=2, max_length=32)
    name: str = Field(..., min_length=2, max_length=80)
    description: Optional[str] = ""
    daily_base_price_ugx: Decimal = Decimal("0.00")
    daily_base_price_usd: Decimal = Decimal("0.00")
    supported_periods: List[str] = ["daily", "weekly", "monthly", "yearly"]
    features: List[str] = []
    entitlements: Dict[str, Any] = {}
    is_active: bool = True
    sort_order: int = 50


class PlanUpdatePayload(BaseModel):
    name: Optional[str] = None
    description: Optional[str] = None
    daily_base_price_ugx: Optional[Decimal] = None
    daily_base_price_usd: Optional[Decimal] = None
    supported_periods: Optional[List[str]] = None
    features: Optional[List[str]] = None
    entitlements: Optional[Dict[str, Any]] = None
    is_active: Optional[bool] = None
    sort_order: Optional[int] = None


class BillingRulesUpdatePayload(BaseModel):
    daily_multiplier: Decimal = Decimal("1.0000")
    weekly_multiplier: Decimal = Decimal("0.9500")
    monthly_multiplier: Decimal = Decimal("0.9300")
    yearly_multiplier: Decimal = Decimal("0.9000")
    default_daily_price_ugx: Decimal = Decimal("1000.00")
    usd_to_ugx_rate: Decimal = Decimal("3700.0000")
    grace_period_days: int = 3
    price_protection_enabled: bool = True
    proration_mode: str = "immediate_credit"
    reminder_days_before: List[int] = [7, 3, 1, 0]


class PriceOverridePayload(BaseModel):
    tier_id: int
    plan_code: str
    billing_period: str
    currency: str
    override_price: Optional[Decimal] = None
    promotional_price: Optional[Decimal] = None
    promo_ends_at: Optional[datetime] = None
    is_enabled: bool = True


class ComplimentaryGrantCreatePayload(BaseModel):
    user_identifier: str = Field(..., description="User UUID or email address")
    tier_code: str = "DIAMOND"
    grant_type: str = "complimentary"
    duration_days: Optional[int] = 30
    reason: str = Field(..., min_length=3)
    custom_entitlements: Optional[Dict[str, Any]] = None


class GroupCreatePayload(BaseModel):
    name: str
    slug: str
    description: Optional[str] = None
    tier_code: str = "GOLD"
    expires_at: Optional[datetime] = None
    is_active: bool = True


class GroupMemberAddPayload(BaseModel):
    user_identifier: str = Field(..., description="User UUID or email address")
    reason: Optional[str] = "Added by administrator"
    duration_days: Optional[int] = None


class GlobalFreeAccessUpdatePayload(BaseModel):
    free_access_enabled: bool
    effective_tier_code: str = "GOLD"
    allowed_features: Optional[Dict[str, Any]] = None
    eligible_user_segment: str = "all_authenticated"
    starts_at: Optional[datetime] = None
    ends_at: Optional[datetime] = None
    pause_new_billing: bool = False
    banner_message: Optional[str] = "Free Access Mode is active! Enjoy complimentary streaming."
    reason: str = Field(..., min_length=3)
    confirm_activation: bool = False


class PromotionCreatePayload(BaseModel):
    code: str
    name: str
    description: Optional[str] = None
    discount_type: str = "percentage"
    discount_value: Decimal
    currency: Optional[str] = None
    trial_days: int = 0
    applicable_plans: List[str] = ["SILVER", "GOLD", "DIAMOND"]
    applicable_periods: List[str] = ["daily", "weekly", "monthly", "yearly"]
    first_time_only: bool = False
    max_redemptions: Optional[int] = None
    max_per_user: int = 1
    expires_at: Optional[datetime] = None
    is_active: bool = True


class SubscriberActionPayload(BaseModel):
    action: str = Field(..., description="extend | change_tier | pause | resume | cancel | suspend | activate")
    tier_code: Optional[str] = None
    extend_days: Optional[int] = None
    reason: str = "Administrative adjustment"


class RefundProcessPayload(BaseModel):
    action: str = Field(..., description="approve | reject")
    admin_notes: Optional[str] = None
    revoke_subscription: bool = True


async def _resolve_user_uuid(db: AsyncSession, identifier: str) -> str:
    clean = identifier.strip()
    # Try UUID match first
    res = await db.execute(
        text(
            """
            SELECT id::text FROM public.profiles
            WHERE id::text = :ident OR LOWER(email) = LOWER(:ident) OR LOWER(username) = LOWER(:ident)
            LIMIT 1
            """
        ),
        {"ident": clean},
    )
    row = res.first()
    if row:
        return str(row[0])

    auth_res = await db.execute(
        text(
            """
            SELECT id::text FROM auth.users
            WHERE id::text = :ident OR LOWER(email) = LOWER(:ident)
            LIMIT 1
            """
        ),
        {"ident": clean},
    )
    auth_row = auth_res.first()
    if auth_row:
        return str(auth_row[0])
    raise HTTPException(status_code=404, detail=f"No user found matching '{identifier}'")


# ── 1. Real Revenue Analytics & Overview ─────────────────────────────────────


@router.get("/overview", dependencies=[Depends(RoleChecker(ADMIN_ROLES))])
async def get_subscription_revenue_overview(db: AsyncSession = Depends(get_db)):
    """
    Computes 100% real PostgreSQL revenue & subscriber analytics separated by currency (UGX and USD).
    Never mixes currencies without disclosure and never uses random.randint.
    """
    # Revenue by currency & time window
    rev_res = await db.execute(
        text(
            """
            SELECT
                currency,
                COALESCE(SUM(amount) FILTER (WHERE status = 'completed' AND created_at >= CURRENT_DATE), 0) AS today_gross,
                COALESCE(SUM(amount) FILTER (WHERE status = 'completed' AND created_at >= DATE_TRUNC('week', CURRENT_DATE)), 0) AS week_gross,
                COALESCE(SUM(amount) FILTER (WHERE status = 'completed' AND created_at >= DATE_TRUNC('month', CURRENT_DATE)), 0) AS month_gross,
                COALESCE(SUM(amount) FILTER (WHERE status = 'completed' AND created_at >= DATE_TRUNC('year', CURRENT_DATE)), 0) AS year_gross,
                COALESCE(SUM(amount) FILTER (WHERE status = 'completed'), 0) AS all_time_gross,
                COALESCE(SUM(fee_amount) FILTER (WHERE status = 'completed'), 0) AS total_fees,
                COUNT(*) FILTER (WHERE status = 'completed') AS completed_count,
                COUNT(*) FILTER (WHERE status = 'pending') AS pending_count,
                COUNT(*) FILTER (WHERE status = 'failed') AS failed_count,
                COUNT(*) FILTER (WHERE status IN ('refunded', 'partially_refunded')) AS refunded_count
            FROM public.payment_transactions
            GROUP BY currency
            """
        )
    )
    revenue_by_currency: Dict[str, Dict[str, Any]] = {
        "UGX": {
            "currency": "UGX",
            "today_gross": "0",
            "week_gross": "0",
            "month_gross": "0",
            "year_gross": "0",
            "all_time_gross": "0",
            "total_refunds": "0",
            "total_fees": "0",
            "net_revenue": "0",
            "completed_count": 0,
            "pending_count": 0,
            "failed_count": 0,
            "refunded_count": 0,
        },
        "USD": {
            "currency": "USD",
            "today_gross": "0.00",
            "week_gross": "0.00",
            "month_gross": "0.00",
            "year_gross": "0.00",
            "all_time_gross": "0.00",
            "total_refunds": "0.00",
            "total_fees": "0.00",
            "net_revenue": "0.00",
            "completed_count": 0,
            "pending_count": 0,
            "failed_count": 0,
            "refunded_count": 0,
        },
    }
    for row in rev_res.fetchall():
        cur = str(row[0] or "UGX").upper()
        if cur not in revenue_by_currency:
            continue
        all_gross = to_decimal(row[5], "0")
        fees = to_decimal(row[6], "0")
        revenue_by_currency[cur].update(
            {
                "today_gross": str(round_currency(to_decimal(row[1], "0"), cur)),
                "week_gross": str(round_currency(to_decimal(row[2], "0"), cur)),
                "month_gross": str(round_currency(to_decimal(row[3], "0"), cur)),
                "year_gross": str(round_currency(to_decimal(row[4], "0"), cur)),
                "all_time_gross": str(round_currency(all_gross, cur)),
                "total_fees": str(round_currency(fees, cur)),
                "net_revenue": str(round_currency(max(Decimal("0"), all_gross - fees), cur)),
                "completed_count": int(row[7] or 0),
                "pending_count": int(row[8] or 0),
                "failed_count": int(row[9] or 0),
                "refunded_count": int(row[10] or 0),
            }
        )

    # Subtract completed refunds from net_revenue per currency
    ref_res = await db.execute(
        text(
            """
            SELECT currency, COALESCE(SUM(amount), 0)
            FROM public.refunds
            WHERE status = 'completed'
            GROUP BY currency
            """
        )
    )
    for r_row in ref_res.fetchall():
        cur = str(r_row[0] or "UGX").upper()
        if cur in revenue_by_currency:
            ref_amt = to_decimal(r_row[1], "0")
            gross = to_decimal(revenue_by_currency[cur]["all_time_gross"], "0")
            fees = to_decimal(revenue_by_currency[cur]["total_fees"], "0")
            net = max(Decimal("0"), gross - ref_amt - fees)
            revenue_by_currency[cur]["total_refunds"] = str(round_currency(ref_amt, cur))
            revenue_by_currency[cur]["net_revenue"] = str(round_currency(net, cur))

    # Subscriber counts by status & plan
    sub_counts_res = await db.execute(
        text(
            """
            SELECT
                COUNT(*) FILTER (WHERE status IN ('active', 'cancelled_at_period_end') AND (ends_at IS NULL OR ends_at > NOW())) AS active_paid,
                COUNT(*) FILTER (WHERE status = 'trial' AND (ends_at IS NULL OR ends_at > NOW())) AS active_trial,
                COUNT(*) FILTER (WHERE status = 'grace_period') AS grace_period,
                COUNT(*) FILTER (WHERE status = 'pending_payment') AS pending_payment,
                COUNT(*) FILTER (WHERE status IN ('cancelled', 'cancelled_at_period_end')) AS cancelled_total,
                COUNT(*) FILTER (WHERE status = 'expired' OR (ends_at IS NOT NULL AND ends_at <= NOW())) AS expired_total
            FROM public.user_subscriptions
            """
        )
    )
    sc = sub_counts_res.first()

    comp_count_res = await db.execute(
        text(
            """
            SELECT COUNT(*) FROM public.complimentary_access_grants
            WHERE is_active = TRUE AND revoked_at IS NULL AND (expires_at IS NULL OR expires_at > NOW())
            """
        )
    )
    comp_active = int(comp_count_res.scalar() or 0)

    grp_count_res = await db.execute(
        text(
            """
            SELECT COUNT(*) FROM public.group_memberships
            WHERE is_active = TRUE AND revoked_at IS NULL AND (expires_at IS NULL OR expires_at > NOW())
            """
        )
    )
    group_active = int(grp_count_res.scalar() or 0)

    # Revenue breakdown by Plan (SILVER, GOLD, DIAMOND)
    by_plan_res = await db.execute(
        text(
            """
            SELECT COALESCE(plan_code, 'SILVER') AS plan, currency,
                   COUNT(*) FILTER (WHERE status = 'completed') AS tx_count,
                   COALESCE(SUM(amount) FILTER (WHERE status = 'completed'), 0) AS revenue
            FROM public.payment_transactions
            GROUP BY COALESCE(plan_code, 'SILVER'), currency
            ORDER BY revenue DESC
            """
        )
    )
    revenue_by_plan = [
        {
            "plan_code": str(r[0]).upper(),
            "currency": str(r[1] or "UGX").upper(),
            "transactions": int(r[2] or 0),
            "revenue": str(round_currency(to_decimal(r[3], "0"), str(r[1] or "UGX"))),
        }
        for r in by_plan_res.fetchall()
    ]

    # Revenue breakdown by Billing Period
    by_period_res = await db.execute(
        text(
            """
            SELECT COALESCE(billing_period, 'monthly') AS period, currency,
                   COUNT(*) FILTER (WHERE status = 'completed') AS tx_count,
                   COALESCE(SUM(amount) FILTER (WHERE status = 'completed'), 0) AS revenue
            FROM public.payment_transactions
            GROUP BY COALESCE(billing_period, 'monthly'), currency
            ORDER BY revenue DESC
            """
        )
    )
    revenue_by_period = [
        {
            "billing_period": str(r[0]).lower(),
            "currency": str(r[1] or "UGX").upper(),
            "transactions": int(r[2] or 0),
            "revenue": str(round_currency(to_decimal(r[3], "0"), str(r[1] or "UGX"))),
        }
        for r in by_period_res.fetchall()
    ]

    # Revenue breakdown by Payment Method / Provider
    by_method_res = await db.execute(
        text(
            """
            SELECT COALESCE(payment_method_type, provider, 'flutterwave') AS method,
                   provider, currency,
                   COUNT(*) FILTER (WHERE status = 'completed') AS tx_count,
                   COALESCE(SUM(amount) FILTER (WHERE status = 'completed'), 0) AS revenue
            FROM public.payment_transactions
            GROUP BY COALESCE(payment_method_type, provider, 'flutterwave'), provider, currency
            ORDER BY revenue DESC
            """
        )
    )
    revenue_by_method = [
        {
            "payment_method": str(r[0]),
            "provider": str(r[1]),
            "currency": str(r[2] or "UGX").upper(),
            "transactions": int(r[3] or 0),
            "revenue": str(round_currency(to_decimal(r[4], "0"), str(r[2] or "UGX"))),
        }
        for r in by_method_res.fetchall()
    ]

    # Global Free-Access status
    pol_res = await db.execute(
        text(
            """
            SELECT free_access_enabled, effective_tier_code, eligible_user_segment,
                   starts_at, ends_at, pause_new_billing, banner_message, reason
            FROM public.global_access_policies
            WHERE id = 1
            """
        )
    )
    pol = pol_res.first()

    active_paid_count = int(sc[0] or 0) if sc else 0
    cancelled_count = int(sc[4] or 0) if sc else 0
    total_base = max(1, active_paid_count + cancelled_count)
    churn_rate_pct = float(int(((cancelled_count / total_base) * 10000.0))) / 100.0 if active_paid_count > 0 else 0.0

    ugx_month = to_decimal(revenue_by_currency["UGX"]["month_gross"], "0")
    ugx_arpu = round_currency(ugx_month / Decimal(str(max(1, active_paid_count))), "UGX") if active_paid_count > 0 else Decimal("0")

    return {
        "revenue_by_currency": revenue_by_currency,
        "subscribers": {
            "active_paid": active_paid_count,
            "active_trial": int(sc[1] or 0) if sc else 0,
            "grace_period": int(sc[2] or 0) if sc else 0,
            "pending_payment": int(sc[3] or 0) if sc else 0,
            "cancelled": cancelled_count,
            "expired": int(sc[5] or 0) if sc else 0,
            "complimentary_active": comp_active,
            "group_access_active": group_active,
            "churn_rate_percent": churn_rate_pct,
            "arpu_ugx": str(ugx_arpu),
        },
        "revenue_by_plan": revenue_by_plan,
        "revenue_by_period": revenue_by_period,
        "revenue_by_method": revenue_by_method,
        "global_free_access": {
            "free_access_enabled": bool(pol[0]) if pol else False,
            "effective_tier_code": pol[1] if pol else "GOLD",
            "eligible_user_segment": pol[2] if pol else "all_authenticated",
            "starts_at": pol[3].isoformat() if pol and pol[3] else None,
            "ends_at": pol[4].isoformat() if pol and pol[4] else None,
            "pause_new_billing": bool(pol[5]) if pol else False,
            "banner_message": pol[6] if pol else "",
            "reason": pol[7] if pol else None,
        },
    }


# ── 2. Package & Entitlement Configuration (SILVER / GOLD / DIAMOND) ─────────


@router.get("/plans", dependencies=[Depends(RoleChecker(ADMIN_ROLES))])
async def admin_list_plans(
    currency: str = Query("UGX"),
    db: AsyncSession = Depends(get_db),
):
    return await get_all_plans_with_pricing(db, display_currency=currency, include_inactive=True)


@router.put("/plans/{tier_id}", dependencies=[Depends(RoleChecker(["super_admin", "admin", "finance_admin"]))])
async def admin_update_plan(
    tier_id: int,
    payload: PlanUpdatePayload,
    request: Request,
    admin: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Updates a subscription package's daily base price (UGX & USD), supported periods,
    features list, and structured entitlements, recording price history in `subscription_price_history`.
    """
    prev_res = await db.execute(
        text(
            """
            SELECT id, code, name, description, daily_base_price_ugx, daily_base_price_usd,
                   supported_periods, features, entitlements, is_active, sort_order
            FROM public.subscription_tiers
            WHERE id = :tid
            LIMIT 1
            """
        ),
        {"tid": tier_id},
    )
    prev = prev_res.first()
    if not prev:
        raise HTTPException(status_code=404, detail="Subscription plan not found")

    prev_ent = prev[8] if isinstance(prev[8], dict) else {}
    new_ent = {**prev_ent, **(payload.entitlements or {})}

    new_ugx = payload.daily_base_price_ugx if payload.daily_base_price_ugx is not None else to_decimal(prev[4], "1000.00")
    new_usd = payload.daily_base_price_usd if payload.daily_base_price_usd is not None else to_decimal(prev[5], "0.30")
    new_name = payload.name if payload.name is not None else prev[2]
    new_desc = payload.description if payload.description is not None else prev[3]
    new_periods = payload.supported_periods if payload.supported_periods is not None else (prev[6] if isinstance(prev[6], list) else ["daily", "weekly", "monthly", "yearly"])
    new_features = payload.features if payload.features is not None else (prev[7] if isinstance(prev[7], list) else [])
    new_active = payload.is_active if payload.is_active is not None else bool(prev[9])
    new_sort = payload.sort_order if payload.sort_order is not None else int(prev[10] or 10)

    max_screens = int(new_ent.get("max_concurrent_streams", 1))
    max_quality = str(new_ent.get("max_stream_quality", "720p"))

    await db.execute(
        text(
            """
            UPDATE public.subscription_tiers
            SET name = :name,
                description = :desc,
                daily_base_price_ugx = :dugx,
                daily_base_price_usd = :dusd,
                price = :dugx,
                max_screens = :screens,
                max_quality = :qual,
                supported_periods = CAST(:periods AS JSONB),
                features = CAST(:features AS JSONB),
                entitlements = CAST(:ent AS JSONB),
                is_active = :active,
                sort_order = :sort,
                updated_at = NOW()
            WHERE id = :tid
            """
        ),
        {
            "name": new_name,
            "desc": new_desc,
            "dugx": new_ugx,
            "dusd": new_usd,
            "screens": max_screens,
            "qual": max_quality,
            "periods": json.dumps(new_periods),
            "features": json.dumps(new_features),
            "ent": json.dumps(new_ent),
            "active": new_active,
            "sort": new_sort,
            "tid": tier_id,
        },
    )

    # Record price history if daily base price changed
    if to_decimal(prev[4]) != to_decimal(new_ugx) or to_decimal(prev[5]) != to_decimal(new_usd):
        await db.execute(
            text(
                """
                INSERT INTO public.subscription_price_history (
                    tier_id, plan_code, change_type, previous_values, new_values, changed_by
                )
                VALUES (
                    :tid, :pcode, 'daily_base_price_update',
                    CAST(:prev AS JSONB), CAST(:new AS JSONB),
                    (SELECT id FROM auth.users WHERE id::text = :aid LIMIT 1)
                )
                """
            ),
            {
                "tid": tier_id,
                "pcode": prev[1],
                "prev": json.dumps({"daily_base_price_ugx": str(prev[4]), "daily_base_price_usd": str(prev[5])}),
                "new": json.dumps({"daily_base_price_ugx": str(new_ugx), "daily_base_price_usd": str(new_usd)}),
                "aid": str(admin.get("sub")),
            },
        )

    req_client = request.client
    await write_audit_log(
        db,
        admin.get("sub"),
        "UPDATE_SUBSCRIPTION_PLAN",
        "subscription_tiers",
        str(tier_id),
        {"daily_base_price_ugx": str(prev[4]), "entitlements": prev_ent},
        {"daily_base_price_ugx": str(new_ugx), "entitlements": new_ent},
        req_client.host if req_client is not None else None,
        request.headers.get("user-agent"),
    )
    await db.commit()
    return {
        "success": True,
        "tier_id": tier_id,
        "code": prev[1],
        "message": f"{new_name} package updated successfully",
    }


# ── 3. Billing Rules, Period Discount Multipliers & Price Overrides ──────────


@router.get("/billing-rules", dependencies=[Depends(RoleChecker(ADMIN_ROLES))])
async def admin_get_billing_rules(db: AsyncSession = Depends(get_db)):
    cfg = await load_billing_rules_config(db)
    ovr_res = await db.execute(
        text(
            """
            SELECT id, tier_id, plan_code, billing_period, currency,
                   override_price, promotional_price, promo_starts_at, promo_ends_at,
                   is_enabled, effective_from, updated_at
            FROM public.subscription_prices
            ORDER BY plan_code ASC, billing_period ASC, currency ASC
            """
        )
    )
    overrides = [
        {
            "id": int(r[0]),
            "tier_id": int(r[1]),
            "plan_code": r[2],
            "billing_period": r[3],
            "currency": r[4],
            "override_price": str(r[5]) if r[5] is not None else None,
            "promotional_price": str(r[6]) if r[6] is not None else None,
            "promo_starts_at": r[7].isoformat() if r[7] else None,
            "promo_ends_at": r[8].isoformat() if r[8] else None,
            "is_enabled": bool(r[9]),
            "effective_from": r[10].isoformat() if r[10] else None,
            "updated_at": r[11].isoformat() if r[11] else None,
        }
        for r in ovr_res.fetchall()
    ]

    hist_res = await db.execute(
        text(
            """
            SELECT id, tier_id, plan_code, change_type, previous_values, new_values, created_at
            FROM public.subscription_price_history
            ORDER BY created_at DESC
            LIMIT 25
            """
        )
    )
    history = [
        {
            "id": int(r[0]),
            "tier_id": int(r[1]) if r[1] else None,
            "plan_code": r[2],
            "change_type": r[3],
            "previous_values": r[4],
            "new_values": r[5],
            "created_at": r[6].isoformat() if r[6] else None,
        }
        for r in hist_res.fetchall()
    ]

    periods_map: Dict[str, Dict[str, Any]] = cfg.get("periods") or {}
    return {
        "periods": {
            k: {
                **v,
                "discount_multiplier": str(v.get("discount_multiplier", "1.0000")),
                "discount_percent": float(to_decimal(v.get("discount_percent", 0))),
            }
            for k, v in periods_map.items()
        },
        "meta": {
            **cfg["meta"],
            "default_daily_price_ugx": str(cfg["meta"]["default_daily_price_ugx"]),
            "usd_to_ugx_rate": str(cfg["meta"]["usd_to_ugx_rate"]),
            "conversion_markup_pct": str(cfg["meta"]["conversion_markup_pct"]),
            "ugx_rounding_unit": str(cfg["meta"]["ugx_rounding_unit"]),
            "usd_rounding_unit": str(cfg["meta"]["usd_rounding_unit"]),
        },
        "overrides": overrides,
        "price_history": history,
    }


@router.put("/billing-rules", dependencies=[Depends(RoleChecker(["super_admin", "admin", "finance_admin"]))])
async def admin_update_billing_rules(
    payload: BillingRulesUpdatePayload,
    request: Request,
    admin: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Updates the period discount multipliers (Daily=1.00, Weekly=0.95, Monthly=0.93, Yearly=0.90),
    exchange rate, grace period days, and price protection rules.
    """
    for name, val in (
        ("daily_multiplier", payload.daily_multiplier),
        ("weekly_multiplier", payload.weekly_multiplier),
        ("monthly_multiplier", payload.monthly_multiplier),
        ("yearly_multiplier", payload.yearly_multiplier),
    ):
        if val <= Decimal("0") or val > Decimal("2.0"):
            raise HTTPException(status_code=400, detail=f"{name} must be between 0.01 and 2.00")

    await db.execute(
        text(
            """
            UPDATE public.subscription_billing_rules
            SET daily_multiplier = :dm,
                weekly_multiplier = :wm,
                monthly_multiplier = :mm,
                yearly_multiplier = :ym,
                default_daily_price_ugx = :ddugx,
                usd_to_ugx_rate = :rate,
                grace_period_days = :grace,
                price_protection_enabled = :pprot,
                proration_mode = :pmode,
                reminder_days_before = CAST(:rem AS JSONB),
                updated_by = (SELECT id FROM auth.users WHERE id::text = :aid LIMIT 1),
                updated_at = NOW()
            WHERE id = 1
            """
        ),
        {
            "dm": payload.daily_multiplier,
            "wm": payload.weekly_multiplier,
            "mm": payload.monthly_multiplier,
            "ym": payload.yearly_multiplier,
            "ddugx": payload.default_daily_price_ugx,
            "rate": payload.usd_to_ugx_rate,
            "grace": payload.grace_period_days,
            "pprot": payload.price_protection_enabled,
            "pmode": payload.proration_mode,
            "rem": json.dumps(payload.reminder_days_before),
            "aid": str(admin.get("sub")),
        },
    )

    await db.execute(
        text(
            """
            INSERT INTO public.subscription_price_history (
                plan_code, change_type, previous_values, new_values, changed_by
            )
            VALUES (
                'ALL', 'billing_multipliers_update',
                '{}'::jsonb, CAST(:new AS JSONB),
                (SELECT id FROM auth.users WHERE id::text = :aid LIMIT 1)
            )
            """
        ),
        {
            "new": json.dumps(payload.model_dump(mode="json")),
            "aid": str(admin.get("sub")),
        },
    )
    req_client = request.client
    await write_audit_log(
        db,
        admin.get("sub"),
        "UPDATE_BILLING_RULES",
        "subscription_billing_rules",
        "1",
        None,
        payload.model_dump(mode="json"),
        req_client.host if req_client is not None else None,
        request.headers.get("user-agent"),
    )
    await db.commit()
    return {"success": True, "message": "Billing period multipliers and pricing rules saved"}


@router.put("/price-overrides", dependencies=[Depends(RoleChecker(["super_admin", "admin", "finance_admin"]))])
async def admin_upsert_price_override(
    payload: PriceOverridePayload,
    admin: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    await db.execute(
        text(
            """
            INSERT INTO public.subscription_prices (
                tier_id, plan_code, billing_period, currency,
                override_price, promotional_price, promo_ends_at, is_enabled,
                updated_by, updated_at
            )
            VALUES (
                :tid, :pcode, :bperiod, :cur,
                :ovr, :promo, :pends, :en,
                (SELECT id FROM auth.users WHERE id::text = :aid LIMIT 1), NOW()
            )
            ON CONFLICT (tier_id, billing_period, currency)
            DO UPDATE SET
                override_price = EXCLUDED.override_price,
                promotional_price = EXCLUDED.promotional_price,
                promo_ends_at = EXCLUDED.promo_ends_at,
                is_enabled = EXCLUDED.is_enabled,
                updated_by = EXCLUDED.updated_by,
                updated_at = NOW()
            """
        ),
        {
            "tid": payload.tier_id,
            "pcode": payload.plan_code.upper(),
            "bperiod": payload.billing_period.lower(),
            "cur": payload.currency.upper(),
            "ovr": payload.override_price,
            "promo": payload.promotional_price,
            "pends": payload.promo_ends_at,
            "en": payload.is_enabled,
            "aid": str(admin.get("sub")),
        },
    )
    await db.commit()
    return {"success": True, "message": "Price override saved"}


@router.delete("/price-overrides/{override_id}", dependencies=[Depends(RoleChecker(["super_admin", "admin", "finance_admin"]))])
async def admin_delete_price_override(override_id: int, db: AsyncSession = Depends(get_db)):
    await db.execute(text("DELETE FROM public.subscription_prices WHERE id = :id"), {"id": override_id})
    await db.commit()
    return {"success": True}


# ── 4. Subscribers Management ────────────────────────────────────────────────


@router.get("/subscribers", dependencies=[Depends(RoleChecker(ADMIN_ROLES))])
async def admin_list_subscribers(
    status: str = Query("all"),
    plan: str = Query("all"),
    search: str = Query(""),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    db: AsyncSession = Depends(get_db),
):
    clauses = []
    params: Dict[str, Any] = {"lim": limit, "off": offset}
    if status and status.lower() != "all":
        clauses.append("LOWER(us.status) = :st")
        params["st"] = status.lower()
    if plan and plan.lower() != "all":
        clauses.append("UPPER(COALESCE(us.plan_code, st.code, 'SILVER')) = :pl")
        params["pl"] = plan.upper()
    if search and search.strip():
        clauses.append("(LOWER(COALESCE(p.email, '')) LIKE :q OR LOWER(COALESCE(p.full_name, '')) LIKE :q OR LOWER(COALESCE(us.payment_ref, '')) LIKE :q)")
        params["q"] = f"%{search.strip().lower()}%"

    where_sql = f"WHERE {' AND '.join(clauses)}" if clauses else ""
    res = await db.execute(
        text(
            f"""
            SELECT us.id, us.user_id, COALESCE(p.email, us.user_id::text) AS email,
                   COALESCE(p.full_name, p.username, 'Subscriber') AS full_name,
                   COALESCE(us.plan_code, st.code, 'SILVER') AS plan_code,
                   us.billing_period, us.currency, us.final_amount, us.unit_price,
                   us.status, us.starts_at, us.ends_at, us.auto_renew,
                   us.cancel_at_period_end, us.payment_method_type, us.provider,
                   us.payment_ref, us.created_at
            FROM public.user_subscriptions us
            LEFT JOIN public.profiles p ON p.id = us.user_id
            LEFT JOIN public.subscription_tiers st ON st.id = us.tier_id
            {where_sql}
            ORDER BY us.created_at DESC
            LIMIT :lim OFFSET :off
            """
        ),
        params,
    )
    items = []
    for r in res.fetchall():
        amt = to_decimal(r[7] or r[8], "0")
        cur = str(r[6] or "UGX")
        items.append(
            {
                "id": int(r[0]),
                "user_id": str(r[1]),
                "user_email": r[2],
                "user_name": r[3],
                "plan_code": str(r[4]).upper(),
                "billing_period": r[5] or "monthly",
                "currency": cur,
                "amount": str(amt),
                "formatted_amount": format_currency(amt, cur),
                "status": r[9],
                "starts_at": r[10].isoformat() if r[10] else None,
                "ends_at": r[11].isoformat() if r[11] else None,
                "auto_renew": bool(r[12]),
                "cancel_at_period_end": bool(r[13]),
                "payment_method": r[14] or r[15] or "flutterwave",
                "provider": r[15] or "flutterwave",
                "payment_ref": r[16],
                "created_at": r[17].isoformat() if r[17] else None,
            }
        )
    return {"subscribers": items, "total": len(items)}


@router.post("/subscribers/{subscription_id}/action", dependencies=[Depends(RoleChecker(["super_admin", "admin", "finance_admin", "support_agent"]))])
async def admin_modify_subscriber(
    subscription_id: int,
    payload: SubscriberActionPayload,
    request: Request,
    admin: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    sub_res = await db.execute(
        text("SELECT id, user_id, status, ends_at, plan_code FROM public.user_subscriptions WHERE id = :id LIMIT 1"),
        {"id": subscription_id},
    )
    sub = sub_res.first()
    if not sub:
        raise HTTPException(status_code=404, detail="Subscription not found")

    sub_id, user_id, prev_status, ends_at, prev_plan = sub
    act = payload.action.lower().strip()
    now = datetime.now(timezone.utc)
    new_status = prev_status
    new_ends = ends_at or now
    new_plan = prev_plan or "SILVER"

    if act == "extend":
        days = int(payload.extend_days or 7)
        base_dt = ends_at if (ends_at and ends_at > now) else now
        new_ends = base_dt + timedelta(days=days)
        new_status = "active"
        await db.execute(
            text("UPDATE public.user_subscriptions SET status = 'active', ends_at = :ends, updated_at = NOW() WHERE id = :id"),
            {"ends": new_ends, "id": sub_id},
        )
    elif act == "change_tier" and payload.tier_code is not None:
        new_plan = str(payload.tier_code).upper()
        await db.execute(
            text(
                """
                UPDATE public.user_subscriptions
                SET plan_code = :pcode,
                    tier_id = COALESCE((SELECT id FROM public.subscription_tiers WHERE UPPER(code) = :pcode LIMIT 1), tier_id),
                    updated_at = NOW()
                WHERE id = :id
                """
            ),
            {"pcode": new_plan, "id": sub_id},
        )
    elif act in ("pause", "suspend", "cancel", "activate", "resume"):
        new_status = (
            "paused" if act == "pause"
            else ("suspended" if act == "suspend"
            else ("cancelled" if act == "cancel" else "active"))
        )
        await db.execute(
            text("UPDATE public.user_subscriptions SET status = :st, updated_at = NOW() WHERE id = :id"),
            {"st": new_status, "id": sub_id},
        )
    else:
        raise HTTPException(status_code=400, detail=f"Unsupported subscriber action '{act}'")

    await db.execute(
        text(
            """
            INSERT INTO public.subscription_events (
                subscription_id, user_id, event_type, from_status, to_status,
                actor_id, actor_type, reason, metadata
            )
            VALUES (
                :sid, :uid, :etype, :fst, :tst,
                (SELECT id FROM auth.users WHERE id::text = :aid LIMIT 1),
                'admin', :reason, CAST(:meta AS JSONB)
            )
            """
        ),
        {
            "sid": sub_id,
            "uid": user_id,
            "etype": f"admin_{act}",
            "fst": prev_status,
            "tst": new_status,
            "aid": str(admin.get("sub")),
            "reason": payload.reason,
            "meta": json.dumps({"new_plan": new_plan, "new_ends_at": new_ends.isoformat() if new_ends else None}),
        },
    )
    req_client = request.client
    await write_audit_log(
        db,
        admin.get("sub"),
        f"SUBSCRIPTION_{act.upper()}",
        "user_subscriptions",
        str(sub_id),
        {"status": prev_status, "plan_code": prev_plan},
        {"status": new_status, "plan_code": new_plan, "reason": payload.reason},
        req_client.host if req_client is not None else None,
        request.headers.get("user-agent"),
    )
    await db.commit()
    return {"success": True, "subscription_id": sub_id, "status": new_status, "plan_code": new_plan}


# ── 5. Complimentary Access Grants & Group-Based Access ──────────────────────


@router.get("/complimentary-grants", dependencies=[Depends(RoleChecker(ADMIN_ROLES))])
async def admin_list_complimentary_grants(db: AsyncSession = Depends(get_db)):
    res = await db.execute(
        text(
            """
            SELECT g.id, g.user_id, COALESCE(p.email, g.user_id::text) AS email,
                   COALESCE(p.full_name, p.username, 'User') AS full_name,
                   g.tier_code, g.grant_type, g.custom_entitlements,
                   g.starts_at, g.expires_at, g.reason, g.is_active,
                   g.revoked_at, g.revocation_reason, g.created_at
            FROM public.complimentary_access_grants g
            LEFT JOIN public.profiles p ON p.id = g.user_id
            ORDER BY g.created_at DESC
            LIMIT 100
            """
        )
    )
    return {
        "grants": [
            {
                "id": str(r[0]),
                "user_id": str(r[1]),
                "user_email": r[2],
                "user_name": r[3],
                "tier_code": r[4],
                "grant_type": r[5],
                "custom_entitlements": r[6] if isinstance(r[6], dict) else {},
                "starts_at": r[7].isoformat() if r[7] else None,
                "expires_at": r[8].isoformat() if r[8] else None,
                "reason": r[9],
                "is_active": bool(r[10]) and r[11] is None,
                "revoked_at": r[11].isoformat() if r[11] else None,
                "revocation_reason": r[12],
                "created_at": r[13].isoformat() if r[13] else None,
            }
            for r in res.fetchall()
        ]
    }


@router.post("/complimentary-grants", dependencies=[Depends(RoleChecker(["super_admin", "admin", "support_agent"]))])
async def admin_create_complimentary_grant(
    payload: ComplimentaryGrantCreatePayload,
    request: Request,
    admin: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    target_uid = await _resolve_user_uuid(db, payload.user_identifier)
    now = datetime.now(timezone.utc)
    dur_days = payload.duration_days
    expires_at = (now + timedelta(days=int(dur_days))) if dur_days is not None else None

    ins = await db.execute(
        text(
            """
            INSERT INTO public.complimentary_access_grants (
                user_id, tier_code, grant_type, custom_entitlements,
                starts_at, expires_at, granted_by, reason, is_active
            )
            VALUES (
                CAST(:uid AS UUID), :tier, :gtype, CAST(:ent AS JSONB),
                NOW(), :exp,
                (SELECT id FROM auth.users WHERE id::text = :aid LIMIT 1),
                :reason, TRUE
            )
            RETURNING id
            """
        ),
        {
            "uid": target_uid,
            "tier": payload.tier_code.upper(),
            "gtype": payload.grant_type,
            "ent": json.dumps(payload.custom_entitlements or {}),
            "exp": expires_at,
            "aid": str(admin.get("sub")),
            "reason": payload.reason.strip(),
        },
    )
    grant_id = str(ins.scalar())

    req_client = request.client
    await write_audit_log(
        db,
        admin.get("sub"),
        "GRANT_COMPLIMENTARY_ACCESS",
        "complimentary_access_grants",
        grant_id,
        None,
        {
            "user_id": target_uid,
            "tier_code": payload.tier_code.upper(),
            "duration_days": payload.duration_days,
            "reason": payload.reason,
        },
        req_client.host if req_client is not None else None,
        request.headers.get("user-agent"),
    )
    await db.commit()
    return {"success": True, "grant_id": grant_id, "user_id": target_uid, "tier_code": payload.tier_code.upper()}


@router.delete("/complimentary-grants/{grant_id}", dependencies=[Depends(RoleChecker(["super_admin", "admin", "support_agent"]))])
async def admin_revoke_complimentary_grant(
    grant_id: str,
    reason: str = Query("Revoked by administrator"),
    admin: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    await db.execute(
        text(
            """
            UPDATE public.complimentary_access_grants
            SET is_active = FALSE,
                revoked_at = NOW(),
                revoked_by = (SELECT id FROM auth.users WHERE id::text = :aid LIMIT 1),
                revocation_reason = :reason
            WHERE id::text = :gid
            """
        ),
        {"aid": str(admin.get("sub")), "reason": reason, "gid": grant_id},
    )
    await db.commit()
    return {"success": True, "message": "Complimentary access grant revoked"}


@router.get("/access-groups", dependencies=[Depends(RoleChecker(ADMIN_ROLES))])
async def admin_list_access_groups(db: AsyncSession = Depends(get_db)):
    res = await db.execute(
        text(
            """
            SELECT ag.id, ag.name, ag.slug, ag.description, ag.tier_code,
                   ag.custom_entitlements, ag.starts_at, ag.expires_at, ag.is_active,
                   COUNT(gm.id) FILTER (WHERE gm.is_active = TRUE AND gm.revoked_at IS NULL) AS member_count
            FROM public.access_groups ag
            LEFT JOIN public.group_memberships gm ON gm.group_id = ag.id
            GROUP BY ag.id
            ORDER BY ag.name ASC
            """
        )
    )
    groups = [
        {
            "id": str(r[0]),
            "name": r[1],
            "slug": r[2],
            "description": r[3],
            "tier_code": r[4],
            "custom_entitlements": r[5] if isinstance(r[5], dict) else {},
            "starts_at": r[6].isoformat() if r[6] else None,
            "expires_at": r[7].isoformat() if r[7] else None,
            "is_active": bool(r[8]),
            "member_count": int(r[9] or 0),
        }
        for r in res.fetchall()
    ]

    mem_res = await db.execute(
        text(
            """
            SELECT gm.id, gm.group_id, ag.name AS group_name, ag.tier_code,
                   gm.user_id, COALESCE(p.email, gm.user_id::text) AS email,
                   COALESCE(p.full_name, p.username, 'User') AS full_name,
                   gm.reason, gm.expires_at, gm.is_active, gm.created_at
            FROM public.group_memberships gm
            JOIN public.access_groups ag ON ag.id = gm.group_id
            LEFT JOIN public.profiles p ON p.id = gm.user_id
            WHERE gm.is_active = TRUE AND gm.revoked_at IS NULL
            ORDER BY gm.created_at DESC
            LIMIT 100
            """
        )
    )
    memberships = [
        {
            "id": str(r[0]),
            "group_id": str(r[1]),
            "group_name": r[2],
            "tier_code": r[3],
            "user_id": str(r[4]),
            "user_email": r[5],
            "user_name": r[6],
            "reason": r[7],
            "expires_at": r[8].isoformat() if r[8] else None,
            "is_active": bool(r[9]),
            "created_at": r[10].isoformat() if r[10] else None,
        }
        for r in mem_res.fetchall()
    ]
    return {"groups": groups, "memberships": memberships}


@router.post("/access-groups", dependencies=[Depends(RoleChecker(["super_admin", "admin"]))])
async def admin_create_or_update_access_group(
    payload: GroupCreatePayload,
    admin: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    ins = await db.execute(
        text(
            """
            INSERT INTO public.access_groups (name, slug, description, tier_code, expires_at, is_active, created_by)
            VALUES (
                :name, :slug, :desc, :tier, :exp, :active,
                (SELECT id FROM auth.users WHERE id::text = :aid LIMIT 1)
            )
            ON CONFLICT (slug) DO UPDATE SET
                name = EXCLUDED.name,
                description = EXCLUDED.description,
                tier_code = EXCLUDED.tier_code,
                expires_at = EXCLUDED.expires_at,
                is_active = EXCLUDED.is_active,
                updated_at = NOW()
            RETURNING id
            """
        ),
        {
            "name": payload.name.strip(),
            "slug": payload.slug.strip().lower(),
            "desc": payload.description,
            "tier": payload.tier_code.upper(),
            "exp": payload.expires_at,
            "active": payload.is_active,
            "aid": str(admin.get("sub")),
        },
    )
    gid = str(ins.scalar())
    await db.commit()
    return {"success": True, "group_id": gid}


@router.post("/access-groups/{group_id}/members", dependencies=[Depends(RoleChecker(["super_admin", "admin", "support_agent"]))])
async def admin_add_user_to_group(
    group_id: str,
    payload: GroupMemberAddPayload,
    admin: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    target_uid = await _resolve_user_uuid(db, payload.user_identifier)
    now = datetime.now(timezone.utc)
    dur_days = payload.duration_days
    expires_at = (now + timedelta(days=int(dur_days))) if dur_days is not None else None

    ins = await db.execute(
        text(
            """
            INSERT INTO public.group_memberships (
                group_id, user_id, added_by, reason, expires_at, is_active, revoked_at
            )
            VALUES (
                CAST(:gid AS UUID), CAST(:uid AS UUID),
                (SELECT id FROM auth.users WHERE id::text = :aid LIMIT 1),
                :reason, :exp, TRUE, NULL
            )
            ON CONFLICT (group_id, user_id) DO UPDATE SET
                is_active = TRUE,
                revoked_at = NULL,
                reason = EXCLUDED.reason,
                expires_at = EXCLUDED.expires_at
            RETURNING id
            """
        ),
        {
            "gid": group_id,
            "uid": target_uid,
            "aid": str(admin.get("sub")),
            "reason": payload.reason,
            "exp": expires_at,
        },
    )
    mid = str(ins.scalar())
    await db.commit()
    return {"success": True, "membership_id": mid, "user_id": target_uid}


@router.delete("/access-groups/members/{membership_id}", dependencies=[Depends(RoleChecker(["super_admin", "admin", "support_agent"]))])
async def admin_remove_group_member(
    membership_id: str,
    admin: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    await db.execute(
        text(
            """
            UPDATE public.group_memberships
            SET is_active = FALSE,
                revoked_at = NOW(),
                revoked_by = (SELECT id FROM auth.users WHERE id::text = :aid LIMIT 1)
            WHERE id::text = :mid
            """
        ),
        {"aid": str(admin.get("sub")), "mid": membership_id},
    )
    await db.commit()
    return {"success": True}


# ── 6. Global Free-Access Mode ───────────────────────────────────────────────


@router.get("/global-free-access", dependencies=[Depends(RoleChecker(ADMIN_ROLES))])
async def admin_get_global_free_access(db: AsyncSession = Depends(get_db)):
    res = await db.execute(
        text(
            """
            SELECT free_access_enabled, effective_tier_code, allowed_features,
                   eligible_user_segment, starts_at, ends_at, pause_new_billing,
                   banner_message, reason, updated_at
            FROM public.global_access_policies
            WHERE id = 1
            """
        )
    )
    row = res.first()
    if not row:
        return {"free_access_enabled": False}
    return {
        "free_access_enabled": bool(row[0]),
        "effective_tier_code": row[1],
        "allowed_features": row[2] if isinstance(row[2], dict) else {},
        "eligible_user_segment": row[3],
        "starts_at": row[4].isoformat() if row[4] else None,
        "ends_at": row[5].isoformat() if row[5] else None,
        "pause_new_billing": bool(row[6]),
        "banner_message": row[7],
        "reason": row[8],
        "updated_at": row[9].isoformat() if row[9] else None,
    }


@router.put("/global-free-access", dependencies=[Depends(RoleChecker(["super_admin", "admin"]))])
async def admin_update_global_free_access(
    payload: GlobalFreeAccessUpdatePayload,
    request: Request,
    admin: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if payload.free_access_enabled and not payload.confirm_activation:
        raise HTTPException(
            status_code=400,
            detail="Enabling Global Free-Access Mode requires explicit administrator confirmation (confirm_activation=True).",
        )

    await db.execute(
        text(
            """
            UPDATE public.global_access_policies
            SET free_access_enabled = :en,
                effective_tier_code = :tier,
                allowed_features = COALESCE(CAST(:feat AS JSONB), allowed_features),
                eligible_user_segment = :seg,
                starts_at = :starts,
                ends_at = :ends,
                pause_new_billing = :pause,
                banner_message = :banner,
                reason = :reason,
                updated_by = (SELECT id FROM auth.users WHERE id::text = :aid LIMIT 1),
                updated_at = NOW()
            WHERE id = 1
            """
        ),
        {
            "en": payload.free_access_enabled,
            "tier": payload.effective_tier_code.upper(),
            "feat": json.dumps(payload.allowed_features) if payload.allowed_features is not None else None,
            "seg": payload.eligible_user_segment,
            "starts": payload.starts_at,
            "ends": payload.ends_at,
            "pause": payload.pause_new_billing,
            "banner": payload.banner_message,
            "reason": payload.reason,
            "aid": str(admin.get("sub")),
        },
    )
    req_client = request.client
    await write_audit_log(
        db,
        admin.get("sub"),
        "TOGGLE_GLOBAL_FREE_ACCESS",
        "global_access_policies",
        "1",
        None,
        payload.model_dump(mode="json"),
        req_client.host if req_client is not None else None,
        request.headers.get("user-agent"),
    )
    await db.commit()
    return {
        "success": True,
        "free_access_enabled": payload.free_access_enabled,
        "effective_tier_code": payload.effective_tier_code.upper(),
    }


# ── 7. Promotions & Coupons CRUD ─────────────────────────────────────────────


@router.get("/promotions", dependencies=[Depends(RoleChecker(ADMIN_ROLES))])
async def admin_list_promotions(db: AsyncSession = Depends(get_db)):
    res = await db.execute(
        text(
            """
            SELECT id, code, name, description, discount_type, discount_value,
                   currency, trial_days, applicable_plans, applicable_periods,
                   first_time_only, max_redemptions, max_per_user, current_redemptions,
                   starts_at, expires_at, is_active, created_at
            FROM public.promotions
            ORDER BY created_at DESC
            """
        )
    )
    return {
        "promotions": [
            {
                "id": str(r[0]),
                "code": r[1],
                "name": r[2],
                "description": r[3],
                "discount_type": r[4],
                "discount_value": str(r[5]),
                "currency": r[6],
                "trial_days": int(r[7] or 0),
                "applicable_plans": r[8] if isinstance(r[8], list) else ["SILVER", "GOLD", "DIAMOND"],
                "applicable_periods": r[9] if isinstance(r[9], list) else ["daily", "weekly", "monthly", "yearly"],
                "first_time_only": bool(r[10]),
                "max_redemptions": r[11],
                "max_per_user": int(r[12] or 1),
                "current_redemptions": int(r[13] or 0),
                "starts_at": r[14].isoformat() if r[14] else None,
                "expires_at": r[15].isoformat() if r[15] else None,
                "is_active": bool(r[16]),
                "created_at": r[17].isoformat() if r[17] else None,
            }
            for r in res.fetchall()
        ]
    }


@router.post("/promotions", dependencies=[Depends(RoleChecker(["super_admin", "admin", "finance_admin"]))])
async def admin_create_promotion(
    payload: PromotionCreatePayload,
    admin: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    clean_code = payload.code.strip().upper()
    ins = await db.execute(
        text(
            """
            INSERT INTO public.promotions (
                code, name, description, discount_type, discount_value,
                currency, trial_days, applicable_plans, applicable_periods,
                first_time_only, max_redemptions, max_per_user, expires_at, is_active,
                created_by
            )
            VALUES (
                :code, :name, :desc, :dtype, :dval,
                :cur, :tdays, CAST(:plans AS JSONB), CAST(:periods AS JSONB),
                :fto, :maxr, :maxu, :exp, :active,
                (SELECT id FROM auth.users WHERE id::text = :aid LIMIT 1)
            )
            ON CONFLICT (code) DO UPDATE SET
                name = EXCLUDED.name,
                description = EXCLUDED.description,
                discount_type = EXCLUDED.discount_type,
                discount_value = EXCLUDED.discount_value,
                currency = EXCLUDED.currency,
                trial_days = EXCLUDED.trial_days,
                applicable_plans = EXCLUDED.applicable_plans,
                applicable_periods = EXCLUDED.applicable_periods,
                first_time_only = EXCLUDED.first_time_only,
                max_redemptions = EXCLUDED.max_redemptions,
                max_per_user = EXCLUDED.max_per_user,
                expires_at = EXCLUDED.expires_at,
                is_active = EXCLUDED.is_active
            RETURNING id
            """
        ),
        {
            "code": clean_code,
            "name": payload.name.strip(),
            "desc": payload.description,
            "dtype": payload.discount_type,
            "dval": payload.discount_value,
            "cur": str(payload.currency).upper() if payload.currency is not None else None,
            "tdays": payload.trial_days,
            "plans": json.dumps([p.upper() for p in payload.applicable_plans]),
            "periods": json.dumps([p.lower() for p in payload.applicable_periods]),
            "fto": payload.first_time_only,
            "maxr": payload.max_redemptions,
            "maxu": payload.max_per_user,
            "exp": payload.expires_at,
            "active": payload.is_active,
            "aid": str(admin.get("sub")),
        },
    )
    pid = str(ins.scalar())
    await db.commit()
    return {"success": True, "promotion_id": pid, "code": clean_code}


@router.delete("/promotions/{promo_id}", dependencies=[Depends(RoleChecker(["super_admin", "admin", "finance_admin"]))])
async def admin_deactivate_promotion(promo_id: str, db: AsyncSession = Depends(get_db)):
    await db.execute(
        text("UPDATE public.promotions SET is_active = FALSE WHERE id::text = :pid OR UPPER(code) = UPPER(:pid)"),
        {"pid": promo_id},
    )
    await db.commit()
    return {"success": True}


# ── 8. Payments, Invoices, Refunds & Reconciliation ──────────────────────────


@router.get("/invoices", dependencies=[Depends(RoleChecker(ADMIN_ROLES))])
async def admin_list_invoices(limit: int = Query(50, ge=1, le=200), db: AsyncSession = Depends(get_db)):
    res = await db.execute(
        text(
            """
            SELECT i.id, i.invoice_number, i.user_id, COALESCE(p.email, i.user_id::text) AS email,
                   i.plan_code, i.plan_name, i.billing_period, i.currency,
                   i.subtotal, i.discount_amount, i.total_amount,
                   i.payment_method, i.provider, i.tx_ref, i.status, i.issued_at
            FROM public.invoices i
            LEFT JOIN public.profiles p ON p.id = i.user_id
            ORDER BY i.issued_at DESC
            LIMIT :lim
            """
        ),
        {"lim": limit},
    )
    return {
        "invoices": [
            {
                "id": int(r[0]),
                "invoice_number": r[1],
                "user_id": str(r[2]),
                "user_email": r[3],
                "plan_code": r[4],
                "plan_name": r[5],
                "billing_period": r[6],
                "currency": r[7],
                "subtotal": str(r[8]),
                "discount_amount": str(r[9]),
                "total_amount": str(r[10]),
                "formatted_total": format_currency(to_decimal(r[10], "0"), str(r[7] or "UGX")),
                "payment_method": r[11],
                "provider": r[12],
                "tx_ref": r[13],
                "status": r[14],
                "issued_at": r[15].isoformat() if r[15] else None,
            }
            for r in res.fetchall()
        ]
    }


@router.get("/refunds", dependencies=[Depends(RoleChecker(ADMIN_ROLES))])
async def admin_list_refunds(db: AsyncSession = Depends(get_db)):
    res = await db.execute(
        text(
            """
            SELECT r.id, r.payment_transaction_id, r.invoice_id, r.user_id,
                   COALESCE(p.email, r.user_id::text) AS email,
                   r.amount, r.currency, r.reason, r.status, r.provider,
                   r.admin_notes, r.requested_at, r.processed_at,
                   pt.tx_ref, pt.plan_code
            FROM public.refunds r
            LEFT JOIN public.profiles p ON p.id = r.user_id
            LEFT JOIN public.payment_transactions pt ON pt.id = r.payment_transaction_id
            ORDER BY r.requested_at DESC
            LIMIT 100
            """
        )
    )
    return {
        "refunds": [
            {
                "id": int(r[0]),
                "payment_transaction_id": int(r[1]),
                "invoice_id": int(r[2]) if r[2] else None,
                "user_id": str(r[3]),
                "user_email": r[4],
                "amount": str(r[5]),
                "formatted_amount": format_currency(to_decimal(r[5], "0"), str(r[6] or "UGX")),
                "currency": r[6],
                "reason": r[7],
                "status": r[8],
                "provider": r[9],
                "admin_notes": r[10],
                "requested_at": r[11].isoformat() if r[11] else None,
                "processed_at": r[12].isoformat() if r[12] else None,
                "tx_ref": r[13],
                "plan_code": r[14],
            }
            for r in res.fetchall()
        ]
    }


@router.post("/refunds/{refund_id}/process", dependencies=[Depends(RoleChecker(["super_admin", "admin", "finance_admin"]))])
async def admin_process_refund(
    refund_id: int,
    payload: RefundProcessPayload,
    request: Request,
    admin: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    ref_res = await db.execute(
        text(
            """
            SELECT r.id, r.payment_transaction_id, r.invoice_id, r.user_id,
                   r.amount, r.currency, r.status, pt.subscription_id
            FROM public.refunds r
            LEFT JOIN public.payment_transactions pt ON pt.id = r.payment_transaction_id
            WHERE r.id = :rid
            LIMIT 1
            """
        ),
        {"rid": refund_id},
    )
    ref_row = ref_res.first()
    if not ref_row:
        raise HTTPException(status_code=404, detail="Refund request not found")

    (rid, tx_id, inv_id, user_id, amount, currency, cur_status, sub_id) = ref_row
    action = payload.action.lower().strip()
    new_status = "completed" if action == "approve" else "rejected"

    await db.execute(
        text(
            """
            UPDATE public.refunds
            SET status = :st,
                admin_notes = :notes,
                reviewed_by = (SELECT id FROM auth.users WHERE id::text = :aid LIMIT 1),
                processed_at = NOW()
            WHERE id = :rid
            """
        ),
        {
            "st": new_status,
            "notes": payload.admin_notes,
            "aid": str(admin.get("sub")),
            "rid": rid,
        },
    )

    if new_status == "completed":
        await db.execute(
            text("UPDATE public.payment_transactions SET status = 'refunded', updated_at = NOW() WHERE id = :txid"),
            {"txid": tx_id},
        )
        if inv_id:
            await db.execute(
                text("UPDATE public.invoices SET status = 'refunded' WHERE id = :invid"),
                {"invid": inv_id},
            )
        if payload.revoke_subscription and sub_id:
            await db.execute(
                text("UPDATE public.user_subscriptions SET status = 'cancelled', ends_at = NOW(), updated_at = NOW() WHERE id = :sid"),
                {"sid": sub_id},
            )

    req_client = request.client
    await write_audit_log(
        db,
        admin.get("sub"),
        f"REFUND_{new_status.upper()}",
        "refunds",
        str(rid),
        {"status": cur_status},
        {"status": new_status, "amount": str(amount), "currency": currency, "notes": payload.admin_notes},
        req_client.host if req_client is not None else None,
        request.headers.get("user-agent"),
    )
    await db.commit()
    return {"success": True, "refund_id": rid, "status": new_status}


@router.get("/devices-downloads", dependencies=[Depends(RoleChecker(ADMIN_ROLES))])
async def admin_list_devices_and_downloads(db: AsyncSession = Depends(get_db)):
    dev_res = await db.execute(
        text(
            """
            SELECT d.id, d.user_id, COALESCE(p.email, d.user_id::text) AS email,
                   d.device_key, d.device_name, d.device_type, d.platform,
                   d.last_ip, d.is_revoked, d.last_active_at
            FROM public.registered_devices d
            LEFT JOIN public.profiles p ON p.id = d.user_id
            WHERE d.is_revoked = FALSE
            ORDER BY d.last_active_at DESC
            LIMIT 50
            """
        )
    )
    dl_res = await db.execute(
        text(
            """
            SELECT dl.id, dl.user_id, COALESCE(p.email, dl.user_id::text) AS email,
                   dl.content_type, dl.content_id, dl.quality, dl.status,
                   dl.size_mb, dl.expires_at, dl.created_at
            FROM public.download_records dl
            LEFT JOIN public.profiles p ON p.id = dl.user_id
            WHERE dl.status NOT IN ('deleted', 'revoked')
            ORDER BY dl.created_at DESC
            LIMIT 50
            """
        )
    )
    return {
        "devices": [
            {
                "id": str(r[0]),
                "user_id": str(r[1]),
                "user_email": r[2],
                "device_key": r[3],
                "device_name": r[4],
                "device_type": r[5],
                "platform": r[6],
                "last_ip": r[7],
                "is_revoked": bool(r[8]),
                "last_active_at": r[9].isoformat() if r[9] else None,
            }
            for r in dev_res.fetchall()
        ],
        "downloads": [
            {
                "id": str(r[0]),
                "user_id": str(r[1]),
                "user_email": r[2],
                "content_type": r[3],
                "content_id": r[4],
                "quality": r[5],
                "status": r[6],
                "size_mb": r[7],
                "expires_at": r[8].isoformat() if r[8] else None,
                "created_at": r[9].isoformat() if r[9] else None,
            }
            for r in dl_res.fetchall()
        ],
    }


@router.post("/plans", dependencies=[Depends(RoleChecker(["super_admin", "admin", "finance_admin"]))])
async def create_subscription_plan(
    payload: PlanCreatePayload,
    admin: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Creates a new dynamic subscription package (e.g., FREE, FAMILY, STUDENT) with
    administrator-controlled prices and decoupled JSONB entitlements.
    """
    code = payload.code.strip().upper().replace(" ", "_")
    dup = await db.execute(
        text("SELECT id FROM public.subscription_tiers WHERE UPPER(COALESCE(code, name, '')) = :code LIMIT 1"),
        {"code": code},
    )
    if dup.first():
        raise HTTPException(status_code=409, detail=f"Subscription package '{code}' already exists")

    ent = dict(payload.entitlements or {})
    max_screens = int(ent.get("max_concurrent_streams", 1))
    max_quality = str(ent.get("max_stream_quality", "720p"))

    ins = await db.execute(
        text(
            """
            INSERT INTO public.subscription_tiers (
                code, name, description, price, daily_base_price_ugx, daily_base_price_usd,
                max_screens, max_quality, supported_periods, features, entitlements,
                is_active, is_archived, sort_order
            )
            VALUES (
                :code, :name, :desc, :dugx, :dugx, :dusd,
                :screens, :qual, CAST(:periods AS JSONB), CAST(:features AS JSONB), CAST(:ent AS JSONB),
                :active, FALSE, :sort
            )
            RETURNING id
            """
        ),
        {
            "code": code,
            "name": payload.name.strip(),
            "desc": payload.description or "",
            "dugx": payload.daily_base_price_ugx,
            "dusd": payload.daily_base_price_usd,
            "screens": max_screens,
            "qual": max_quality,
            "periods": json.dumps(payload.supported_periods or ["daily", "weekly", "monthly", "yearly"]),
            "features": json.dumps(payload.features or []),
            "ent": json.dumps(ent),
            "active": payload.is_active,
            "sort": payload.sort_order,
        },
    )
    new_id = int(ins.scalar() or 0)
    await db.commit()
    return {"ok": True, "tier_id": new_id, "code": code, "name": payload.name.strip()}


@router.post("/plans/{tier_code}/promotional-free", dependencies=[Depends(RoleChecker(ADMIN_ROLES))])
async def admin_make_package_free_promotion(
    tier_code: str,
    payload: dict = Body(...),
    admin: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Dynamic Subscription Control: Make any configured package (e.g. SILVER, GOLD, DIAMOND, FAMILY)
    free for a promotional period without requiring a new Flutter app release.
    Updates global_access_policies dynamically.
    """
    code = tier_code.strip().upper()
    if not code:
        raise HTTPException(status_code=400, detail="tier_code is required")
    if code not in ("SILVER", "GOLD", "DIAMOND", "FAMILY"):
        exists = await db.execute(
            text("SELECT 1 FROM public.subscription_tiers WHERE UPPER(COALESCE(code, name, '')) = :code LIMIT 1"),
            {"code": code},
        )
        if not exists.first():
            raise HTTPException(status_code=400, detail=f"Subscription package '{code}' not found")

    duration_days = max(1, min(int(payload.get("duration_days") or 7), 365))
    enabled = bool(payload.get("enabled", True))
    segment = str(payload.get("eligible_user_segment") or "all_authenticated")
    banner = str(
        payload.get("banner_message")
        or f"Limited-Time Promo: {code.title()} streaming is FREE for {duration_days} days!"
    )
    reason = str(payload.get("reason") or f"Promotional free {code} period ({duration_days}d)")

    now = datetime.now(timezone.utc)
    ends_at = now + timedelta(days=duration_days) if enabled else None

    try:
        existing = (
            await db.execute(text("SELECT id FROM public.global_access_policies ORDER BY updated_at DESC LIMIT 1"))
        ).first()
        if existing:
            await db.execute(
                text(
                    """
                    UPDATE public.global_access_policies
                    SET free_access_enabled = :en,
                        effective_tier_code = :tier,
                        eligible_user_segment = :seg,
                        starts_at = :st,
                        ends_at = :end_at,
                        banner_message = :banner,
                        reason = :reason,
                        updated_at = NOW()
                    WHERE id = :id
                    """
                ),
                {
                    "en": enabled,
                    "tier": code,
                    "seg": segment,
                    "st": now if enabled else None,
                    "end_at": ends_at,
                    "banner": banner,
                    "reason": reason,
                    "id": existing[0],
                },
            )
        else:
            await db.execute(
                text(
                    """
                    INSERT INTO public.global_access_policies (
                        free_access_enabled, effective_tier_code, eligible_user_segment,
                        starts_at, ends_at, banner_message, reason
                    )
                    VALUES (:en, :tier, :seg, :st, :end_at, :banner, :reason)
                    """
                ),
                {
                    "en": enabled,
                    "tier": code,
                    "seg": segment,
                    "st": now if enabled else None,
                    "end_at": ends_at,
                    "banner": banner,
                    "reason": reason,
                },
            )
        await db.commit()
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=f"Could not update promotional free policy: {e}")

    return {
        "ok": True,
        "tier_code": code,
        "free_access_enabled": enabled,
        "duration_days": duration_days,
        "ends_at": ends_at.isoformat() if ends_at else None,
        "banner_message": banner,
    }


@router.post("/plans/{tier_code}/toggle-status", dependencies=[Depends(RoleChecker(ADMIN_ROLES))])
async def admin_toggle_package_status(
    tier_code: str,
    payload: dict = Body(...),
    db: AsyncSession = Depends(get_db),
):
    """Activate or suspend a subscription package dynamically without an app release."""
    code = tier_code.strip().upper()
    is_active = bool(payload.get("is_active", True))
    try:
        res = await db.execute(
            text(
                "UPDATE public.subscription_tiers SET is_active = :act "
                "WHERE UPPER(COALESCE(code, name, '')) = :code RETURNING id, name, is_active"
            ),
            {"act": is_active, "code": code},
        )
        row = res.first()
        await db.commit()
        if not row:
            raise HTTPException(status_code=404, detail=f"Plan {code} not found")
        return {"ok": True, "tier_code": code, "is_active": bool(row[2])}
    except HTTPException:
        raise
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))
