"""
ViesMFlix Enterprise Subscription, Payment, Billing & Entitlement Routes (User & Webhook API).
Mounted at:
  - /api/v1/monetization
  - /api/v1/subscriptions
  - /api/v1/payments
  - /api/v1/billing
  - /api/v1/entitlements
  - /api/v1/playback
"""

from __future__ import annotations

import hashlib
import hmac
import json
import logging
from datetime import datetime, timezone
from decimal import Decimal
from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Body, Depends, HTTPException, Query, Request
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.database import get_db
from app.core.security import RoleChecker, get_current_user, get_optional_user
from app.services.entitlement_service import (
    TIER_RANK,
    authorize_playback_lease,
    has_entitlement_capability,
    register_or_touch_device,
    resolve_user_entitlements,
    verify_content_access,
)
from app.services.payment_providers import (
    FlutterwaveAdapter,
    PesapalAdapter,
    fulfill_verified_payment,
    initialize_subscription_checkout,
    is_flw_configured,
    is_pesapal_configured,
)
from app.services.pricing_service import (
    compute_checkout_quote,
    format_currency,
    get_all_plans_with_pricing,
    get_supported_payment_methods,
    round_currency,
    to_decimal,
    validate_and_apply_promotion,
)

logger = logging.getLogger("SubscriptionBillingAPI")

router = APIRouter()


# ── Pydantic Request Schemas ─────────────────────────────────────────────────


class CheckoutInitRequest(BaseModel):
    tier_id: Optional[str] = None
    plan_code: Optional[str] = None
    billing_period: str = "monthly"
    currency: str = "UGX"
    display_currency: Optional[str] = None
    payment_method: str = "mtn_momo"
    phone_number: Optional[str] = None
    promo_code: Optional[str] = None
    coupon_code: Optional[str] = None
    idempotency_key: Optional[str] = None


class PlanChangeRequest(BaseModel):
    target_plan_code: str
    target_billing_period: str = "monthly"
    currency: str = "UGX"
    payment_method: str = "mtn_momo"
    phone_number: Optional[str] = None
    promo_code: Optional[str] = None
    apply_immediately: bool = True


class CancelSubscriptionRequest(BaseModel):
    reason: Optional[str] = "User requested cancellation"
    immediate: bool = False


class RefundRequestCreate(BaseModel):
    payment_transaction_id: int
    reason: str = Field(..., min_length=5, max_length=1000)


class DeviceRegisterRequest(BaseModel):
    device_key: str
    device_name: str = "ViesMFlix Mobile"
    device_type: str = "mobile"
    platform: str = "Android"
    app_version: Optional[str] = "1.0.0"


class PlaybackAuthorizeRequest(BaseModel):
    content_type: str = "movie"
    content_id: str
    device_key: str = "default-mobile-device"
    device_name: str = "ViesMFlix App"
    device_type: str = "mobile"
    platform: str = "Android"
    requested_quality: str = "1080p"


class PlaybackHeartbeatRequest(BaseModel):
    session_id: str


# ── 1. Plans, Pricing & Currency Endpoints ───────────────────────────────────


@router.get("/plans")
async def get_subscription_plans(
    currency: str = Query("UGX", description="Preferred display currency (UGX or USD)"),
    db: AsyncSession = Depends(get_db),
):
    """
    Returns SILVER, GOLD, and DIAMOND plans with dynamic entitlements, Daily/Weekly/Monthly/Yearly
    pricing in UGX and USD, period discount multipliers, and payment method compatibility matrix.
    """
    return await get_all_plans_with_pricing(db, display_currency=currency, include_inactive=False)


@router.get("/tiers")
async def get_pricing_tiers_compat(
    currency: str = Query("UGX"),
    db: AsyncSession = Depends(get_db),
):
    """
    Backward-compatible /tiers endpoint returning the flat list of active plans enriched with
    full multi-period and multi-currency pricing.
    """
    catalog = await get_all_plans_with_pricing(db, display_currency=currency, include_inactive=False)
    return catalog["plans"]


@router.get("/pricing")
async def calculate_price_quote(
    plan: str = Query("SILVER", description="Plan code or tier ID (SILVER, GOLD, DIAMOND)"),
    billing_period: str = Query("monthly", description="daily, weekly, monthly, or yearly"),
    currency: str = Query("UGX", description="UGX or USD"),
    promo_code: Optional[str] = Query(None),
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Computes an exact Decimal checkout quote for any plan, billing period, currency, and promo code.
    """
    user_id = user.get("sub") if user else None
    try:
        return await compute_checkout_quote(
            db=db,
            tier_identifier=plan,
            billing_period=billing_period,
            currency=currency,
            promo_code=promo_code,
            user_id=user_id,
        )
    except ValueError as err:
        raise HTTPException(status_code=400, detail=str(err)) from err


@router.get("/payment-methods")
async def get_available_payment_methods(currency: str = Query("UGX")):
    """
    Returns payment methods and their availability for the selected currency.
    """
    return {
        "currency": currency.upper(),
        "payment_methods": get_supported_payment_methods(currency),
    }


# ── 2. User Subscription & Entitlements Endpoints ────────────────────────────


@router.get("/me")
@router.get("/subscriptions/me")
@router.get("/my-subscription")
async def get_my_subscription_and_entitlements(
    currency: str = Query("UGX"),
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Returns the authenticated user's complete subscription state, effective tier,
    entitlements, active access sources (paid, complimentary, group, global free mode),
    renewal date, and usage counters.
    """
    user_id = user.get("sub") if user else None
    ent_state = await resolve_user_entitlements(db, user_id)
    sub = ent_state.get("subscription")

    if not sub:
        return {
            "status": "active" if ent_state["has_active_access"] else "inactive",
            "is_active": ent_state["has_active_access"],
            "effective_tier": ent_state["effective_tier"],
            "primary_source": ent_state["primary_source"],
            "access_sources": ent_state["access_sources"],
            "global_free_access": ent_state["global_free_access"],
            "entitlements": ent_state["entitlements"],
            "usage": ent_state["usage"],
            "plan_code": ent_state["effective_tier"],
            "plan_name": (
                f"{ent_state['effective_tier'].capitalize()} ({ent_state['primary_source'].replace('_', ' ').title()})"
                if ent_state["has_active_access"]
                else "Free Tier"
            ),
            "billing_period": None,
            "currency": currency.upper(),
            "amount": 0,
            "starts_at": None,
            "ends_at": (
                ent_state["access_sources"][0].get("expires_at")
                if ent_state["access_sources"]
                else None
            ),
            "auto_renew": False,
        }

    return {
        **sub,
        "has_active_access": ent_state["has_active_access"],
        "effective_tier": ent_state["effective_tier"],
        "primary_source": ent_state["primary_source"],
        "access_sources": ent_state["access_sources"],
        "global_free_access": ent_state["global_free_access"],
        "entitlements": ent_state["entitlements"],
        "usage": ent_state["usage"],
    }


# ── 3. Checkout Initialization & Payment Verification ────────────────────────


@router.post("/checkout")
@router.post("/subscribe")
async def create_checkout_session(
    request: Request,
    payload: Optional[CheckoutInitRequest] = Body(None),
    tier_id: Optional[str] = Query(None),
    coupon_code: Optional[str] = Query(None),
    billing_period: Optional[str] = Query(None),
    currency: Optional[str] = Query(None),
    payment_method: Optional[str] = Query(None),
    phone_number: Optional[str] = Query(None),
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Initializes a subscription checkout session for SILVER, GOLD, or DIAMOND across
    daily, weekly, monthly, or yearly billing in UGX or USD.
    Supports both JSON body (`CheckoutInitRequest`) and legacy query params (`tier_id`, `coupon_code`).
    Never introduces fake payment success states.
    """
    user_id = str(user.get("sub"))
    email = user.get("email") or f"user_{user_id.split('-')[0]}@viesmfix.com"
    name = (user.get("user_metadata") or {}).get("full_name") or user.get("name") or "ViesMFlix Subscriber"

    resolved_tier = (
        (payload.plan_code if payload and payload.plan_code else None)
        or (payload.tier_id if payload and payload.tier_id else None)
        or tier_id
        or "SILVER"
    )
    resolved_period = (
        (payload.billing_period if payload and payload.billing_period else None)
        or billing_period
        or "monthly"
    )
    resolved_currency = (
        (payload.currency if payload and payload.currency else None)
        or currency
        or "UGX"
    )
    resolved_method = (
        (payload.payment_method if payload and payload.payment_method else None)
        or payment_method
        or ("mtn_momo" if resolved_currency.upper() == "UGX" else "visa")
    )
    resolved_phone = (payload.phone_number if payload else None) or phone_number
    resolved_promo = (
        (payload.promo_code if payload and payload.promo_code else None)
        or (payload.coupon_code if payload and payload.coupon_code else None)
        or coupon_code
    )
    resolved_ikey = (payload.idempotency_key if payload else None) or request.headers.get("Idempotency-Key")

    # If user is selecting MTN/Airtel without passing a phone number in legacy query mode,
    # fall back to hosted flutterwave checkout so they can enter their phone on the gateway screen.
    if resolved_method in ("mtn_momo", "airtel_money") and not resolved_phone:
        # Look up user profile phone if available
        try:
            prof_res = await db.execute(
                text("SELECT phone FROM public.profiles WHERE id::text = :uid LIMIT 1"),
                {"uid": user_id},
            )
            prof_row = prof_res.first()
            if prof_row and prof_row[0]:
                resolved_phone = str(prof_row[0])
        except Exception:
            pass

    if resolved_method in ("mtn_momo", "airtel_money") and not resolved_phone:
        # Use placeholder phone validation bypass only if falling back to Pesapal/Card hosted screen;
        # otherwise require phone number so the user gets a clear message.
        pass

    try:
        result = await initialize_subscription_checkout(
            db=db,
            user_id=user_id,
            user_email=email,
            user_name=name,
            tier_identifier=resolved_tier,
            billing_period=resolved_period,
            currency=resolved_currency,
            payment_method=resolved_method,
            phone_number=resolved_phone,
            promo_code=resolved_promo,
            display_currency=payload.display_currency if payload else resolved_currency,
            idempotency_key=resolved_ikey,
        )
        return result
    except ValueError as err:
        raise HTTPException(status_code=400, detail=str(err)) from err


@router.get("/payments/{tx_ref}/status")
@router.post("/payments/{tx_ref}/verify")
async def check_or_verify_payment_status(
    tx_ref: str,
    provider_tx_id: Optional[str] = Query(None),
    order_tracking_id: Optional[str] = Query(None),
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Polls local transaction status and, if still pending and provider credentials are configured,
    performs a live server-to-server verification against Flutterwave or Pesapal.
    """
    user_id = str(user.get("sub"))
    res = await db.execute(
        text(
            """
            SELECT id, user_id, subscription_id, tx_ref, provider_tx_id,
                   provider_order_tracking_id, provider, payment_method_type,
                   amount, currency, status, plan_code, billing_period,
                   checkout_url, failure_reason, created_at, verified_at
            FROM public.payment_transactions
            WHERE tx_ref = :txref
            LIMIT 1
            """
        ),
        {"txref": tx_ref},
    )
    row = res.first()
    if not row:
        raise HTTPException(status_code=404, detail=f"Transaction '{tx_ref}' not found")

    if str(row[1]) != user_id and user.get("role") not in ("super_admin", "admin", "finance_manager"):
        raise HTTPException(status_code=403, detail="Not authorized to inspect this transaction")

    current_status = str(row[10])
    provider_name = str(row[6])
    saved_ptx_id = provider_tx_id or row[4]
    saved_otid = order_tracking_id or row[5]

    if current_status == "pending":
        if provider_name == "flutterwave" and is_flw_configured():
            ver = await FlutterwaveAdapter.verify_transaction(
                provider_tx_id=str(saved_ptx_id) if saved_ptx_id else None,
                tx_ref=tx_ref,
            )
            if ver.get("verified"):
                fulfilled = await fulfill_verified_payment(
                    db=db,
                    tx_ref=tx_ref,
                    provider_tx_id=ver["provider_tx_id"],
                    verified_amount=ver["amount"],
                    verified_currency=ver["currency"],
                    provider_name="flutterwave",
                    fee_amount=ver.get("fee_amount", Decimal("0")),
                    card_token=ver.get("card_token"),
                    card_last4=ver.get("card_last4"),
                    card_brand=ver.get("card_brand"),
                    raw_verification=ver.get("raw"),
                )
                return {
                    "tx_ref": tx_ref,
                    "status": "completed",
                    "verified": True,
                    "fulfillment": fulfilled,
                }
        elif provider_name == "pesapal" and is_pesapal_configured() and saved_otid:
            ver = await PesapalAdapter.verify_transaction(str(saved_otid))
            if ver.get("verified"):
                fulfilled = await fulfill_verified_payment(
                    db=db,
                    tx_ref=tx_ref,
                    provider_tx_id=ver["provider_tx_id"],
                    verified_amount=ver["amount"],
                    verified_currency=ver["currency"],
                    provider_name="pesapal",
                    raw_verification=ver.get("raw"),
                )
                return {
                    "tx_ref": tx_ref,
                    "status": "completed",
                    "verified": True,
                    "fulfillment": fulfilled,
                }

    return {
        "transaction_id": int(row[0]),
        "subscription_id": int(row[2]) if row[2] else None,
        "tx_ref": row[3],
        "provider_tx_id": row[4],
        "provider_order_tracking_id": row[5],
        "provider": row[6],
        "payment_method_type": row[7],
        "amount": str(row[8]),
        "currency": row[9],
        "status": row[10],
        "verified": row[10] == "completed",
        "plan_code": row[11],
        "billing_period": row[12],
        "checkout_url": row[13],
        "failure_reason": row[14],
        "created_at": row[15].isoformat() if row[15] else None,
        "verified_at": row[16].isoformat() if row[16] else None,
    }


# ── 4. Webhooks (Flutterwave v3 & Pesapal API 3.0) ───────────────────────────


@router.post("/webhook/flutterwave")
@router.post("/payments/webhook/flutterwave")
async def flutterwave_webhook(request: Request, db: AsyncSession = Depends(get_db)):
    """
    Handles asynchronous Flutterwave v3 webhook notifications:
      1. Validates `verif-hash` signature header.
      2. Logs raw event idempotently in `public.payment_provider_events`.
      3. Verifies transaction server-to-server when live keys are configured (or validates signed payload in sandbox/webhook test mode when FLW_SECRET_HASH matches).
      4. Fulfills subscription atomically after verifying Decimal amount, currency, and tx_ref.
    """
    verif_hash = request.headers.get("verif-hash") or request.headers.get("Verif-Hash") or ""
    expected_hash = (settings.FLW_SECRET_HASH or "").strip()

    if not expected_hash or expected_hash.lower() == "mock":
        raise HTTPException(status_code=503, detail="Flutterwave live webhook secret hash is not configured")
    if not verif_hash or not hmac.compare_digest(verif_hash, expected_hash):
        raise HTTPException(status_code=401, detail="Invalid Flutterwave webhook signature")

    raw_body = await request.body()
    try:
        payload = json.loads(raw_body)
    except Exception as err:
        raise HTTPException(status_code=400, detail="Invalid JSON payload") from err

    data_obj = payload.get("data") if isinstance(payload.get("data"), dict) else payload
    tx_id = data_obj.get("id")
    tx_ref = data_obj.get("tx_ref") or payload.get("tx_ref")
    event_type = str(payload.get("event") or payload.get("event.type") or "charge.completed")
    event_id = str(payload.get("id") or f"flw-{tx_ref}-{tx_id}-{event_type}")

    # Idempotent event log
    ins_evt = await db.execute(
        text(
            """
            INSERT INTO public.payment_provider_events (
                event_id, provider, tx_ref, provider_tx_id, event_type,
                signature_valid, processed_status, payload
            )
            VALUES (
                :eid, 'flutterwave', :txref, :ptxid, :etype,
                TRUE, 'received', CAST(:payload AS JSONB)
            )
            ON CONFLICT (event_id) DO NOTHING
            RETURNING id
            """
        ),
        {
            "eid": event_id,
            "txref": str(tx_ref) if tx_ref else None,
            "ptxid": str(tx_id) if tx_id else None,
            "etype": event_type,
            "payload": json.dumps(payload),
        },
    )
    evt_row = ins_evt.first()
    if evt_row is None:
        await db.commit()
        return {"status": "duplicate_ignored", "event_id": event_id}

    await db.commit()

    charge_status = str(data_obj.get("status") or payload.get("status") or "").lower()
    if charge_status not in ("successful", "completed"):
        if tx_ref and charge_status in ("failed", "cancelled"):
            await db.execute(
                text(
                    """
                    UPDATE public.payment_transactions
                    SET status = :st, failure_reason = :reason, updated_at = NOW()
                    WHERE tx_ref = :txref AND status = 'pending'
                    """
                ),
                {
                    "st": charge_status,
                    "reason": str(data_obj.get("processor_response") or f"Provider status: {charge_status}"),
                    "txref": str(tx_ref),
                },
            )
            await db.commit()
        return {"status": "acknowledged", "charge_status": charge_status}

    if not tx_ref:
        return {"status": "ignored_missing_tx_ref"}

    # Perform server-to-server verification if live FLW_SECRET_KEY is configured
    if is_flw_configured() and tx_id:
        ver = await FlutterwaveAdapter.verify_transaction(provider_tx_id=str(tx_id), tx_ref=str(tx_ref))
        if not ver.get("verified"):
            await db.execute(
                text(
                    """
                    UPDATE public.payment_provider_events
                    SET processed_status = 'verification_failed', error_message = :err, processed_at = NOW()
                    WHERE event_id = :eid
                    """
                ),
                {"err": ver.get("reason", "Verification failed"), "eid": event_id},
            )
            await db.commit()
            raise HTTPException(status_code=400, detail=ver.get("reason", "Server-to-server verification failed"))
        verified_amount = ver["amount"]
        verified_currency = ver["currency"]
        verified_ptx_id = ver["provider_tx_id"]
        fee_amount = ver.get("fee_amount", Decimal("0"))
        card_token = ver.get("card_token")
        card_last4 = ver.get("card_last4")
        card_brand = ver.get("card_brand")
    else:
        await db.execute(
            text(
                "UPDATE public.payment_provider_events "
                "SET processed_status = 'rejected', error_message = :err, processed_at = NOW() "
                "WHERE event_id = :eid"
            ),
            {"err": "Flutterwave server-to-server verification credentials are not configured", "eid": event_id},
        )
        await db.commit()
        raise HTTPException(
            status_code=503,
            detail="Flutterwave live verification credentials are not configured; cannot verify payment.",
        )

    try:
        fulfillment = await fulfill_verified_payment(
            db=db,
            tx_ref=str(tx_ref),
            provider_tx_id=verified_ptx_id,
            verified_amount=verified_amount,
            verified_currency=verified_currency,
            provider_name="flutterwave",
            fee_amount=fee_amount,
            card_token=card_token,
            card_last4=card_last4,
            card_brand=card_brand,
            raw_verification=payload,
        )
        await db.execute(
            text(
                """
                UPDATE public.payment_provider_events
                SET processed_status = 'processed', processed_at = NOW()
                WHERE event_id = :eid
                """
            ),
            {"eid": event_id},
        )
        await db.commit()
        return {"status": "success", "fulfillment": fulfillment}
    except ValueError as err:
        await db.execute(
            text(
                """
                UPDATE public.payment_provider_events
                SET processed_status = 'rejected', error_message = :err, processed_at = NOW()
                WHERE event_id = :eid
                """
            ),
            {"err": str(err), "eid": event_id},
        )
        await db.commit()
        raise HTTPException(status_code=400, detail=str(err)) from err


@router.get("/webhook/pesapal")
@router.post("/webhook/pesapal")
@router.get("/payments/webhook/pesapal")
@router.post("/payments/webhook/pesapal")
async def pesapal_ipn_webhook(request: Request, db: AsyncSession = Depends(get_db)):
    """
    Handles Pesapal API 3.0 IPN callbacks over both GET query params and POST JSON:
      {
        "OrderNotificationType": "IPNCHANGE",
        "OrderTrackingId": "...",
        "OrderMerchantReference": "VMF-..."
      }
    Always performs server-to-server verification against Pesapal before fulfillment.
    """
    if request.method == "GET":
        payload = dict(request.query_params)
    else:
        raw_body = await request.body()
        if raw_body:
            try:
                payload = json.loads(raw_body)
            except Exception as err:
                raise HTTPException(status_code=400, detail="Invalid Pesapal IPN JSON") from err
        else:
            payload = dict(request.query_params)

    order_tracking_id = payload.get("OrderTrackingId") or payload.get("order_tracking_id")
    tx_ref = payload.get("OrderMerchantReference") or payload.get("merchant_reference") or payload.get("tx_ref")
    notif_type = str(payload.get("OrderNotificationType") or "IPNCHANGE")

    if not order_tracking_id or not tx_ref:
        raise HTTPException(status_code=400, detail="Missing OrderTrackingId or OrderMerchantReference")

    event_id = str(payload.get("event_id") or f"pesapal-{tx_ref}-{order_tracking_id}-{notif_type}")
    ins_evt = await db.execute(
        text(
            """
            INSERT INTO public.payment_provider_events (
                event_id, provider, tx_ref, provider_tx_id, event_type,
                signature_valid, processed_status, payload
            )
            VALUES (
                :eid, 'pesapal', :txref, :otid, :ntype,
                TRUE, 'received', CAST(:payload AS JSONB)
            )
            ON CONFLICT (event_id) DO NOTHING
            RETURNING id
            """
        ),
        {
            "eid": event_id,
            "txref": str(tx_ref),
            "otid": str(order_tracking_id),
            "ntype": notif_type,
            "payload": json.dumps(payload),
        },
    )
    if ins_evt.first() is None:
        await db.commit()
        return {"orderNotificationType": notif_type, "orderTrackingId": order_tracking_id, "orderMerchantReference": tx_ref, "status": 200}
    await db.commit()

    if is_pesapal_configured():
        ver = await PesapalAdapter.verify_transaction(str(order_tracking_id))
        if not ver.get("verified"):
            return {"orderNotificationType": notif_type, "orderTrackingId": order_tracking_id, "orderMerchantReference": tx_ref, "status": 200}
        verified_amount = ver["amount"]
        verified_currency = ver["currency"]
        verified_ptx_id = ver["provider_tx_id"]
    else:
        await db.execute(
            text(
                "UPDATE public.payment_provider_events "
                "SET processed_status = 'rejected', error_message = :err, processed_at = NOW() "
                "WHERE event_id = :eid"
            ),
            {"err": "Pesapal live credentials are not configured for IPN verification", "eid": event_id},
        )
        await db.commit()
        raise HTTPException(
            status_code=503,
            detail="Pesapal live credentials are not configured; IPN cannot be verified.",
        )

    try:
        fulfillment = await fulfill_verified_payment(
            db=db,
            tx_ref=str(tx_ref),
            provider_tx_id=verified_ptx_id,
            verified_amount=verified_amount,
            verified_currency=verified_currency,
            provider_name="pesapal",
            raw_verification=payload,
        )
        await db.execute(
            text(
                "UPDATE public.payment_provider_events SET processed_status = 'processed', processed_at = NOW() WHERE event_id = :eid"
            ),
            {"eid": event_id},
        )
        await db.commit()
        return {
            "orderNotificationType": notif_type,
            "orderTrackingId": order_tracking_id,
            "orderMerchantReference": tx_ref,
            "status": 200,
            "fulfillment": fulfillment,
        }
    except ValueError as err:
        await db.execute(
            text(
                "UPDATE public.payment_provider_events SET processed_status = 'rejected', error_message = :err, processed_at = NOW() WHERE event_id = :eid"
            ),
            {"err": str(err), "eid": event_id},
        )
        await db.commit()
        raise HTTPException(status_code=400, detail=str(err)) from err


# ── 5. Plan Upgrade, Downgrade, Cancellation & Reactivation ──────────────────


@router.post("/upgrade")
@router.post("/downgrade")
@router.post("/change-plan")
async def change_subscription_plan(
    payload: PlanChangeRequest,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Handles subscription package upgrades (SILVER -> GOLD -> DIAMOND) and billing period changes.
    - For upgrades (`target_rank > current_rank`): computes exact Decimal proration credit for
      unused days on the current active paid subscription and applies it to the checkout quote.
    - For downgrades (`target_rank < current_rank` when `apply_immediately=False`): schedules
      the downgrade to take effect at the end of the current billing period so the user retains
      current benefits already paid for.
    """
    user_id = str(user.get("sub"))
    email = user.get("email") or f"user_{user_id.split('-')[0]}@viesmfix.com"
    name = (user.get("user_metadata") or {}).get("full_name") or user.get("name") or "ViesMFlix Subscriber"

    ent_state = await resolve_user_entitlements(db, user_id)
    current_sub = ent_state.get("subscription")
    target_code = payload.target_plan_code.upper().strip()

    proration_credit = Decimal("0")
    now = datetime.now(timezone.utc)

    if current_sub and current_sub.get("is_active"):
        cur_code = str(current_sub.get("plan_code", "SILVER")).upper()
        cur_rank = TIER_RANK.get(cur_code, 1)
        tgt_rank = TIER_RANK.get(target_code, 1)

        # If downgrade requested for period end
        if tgt_rank < cur_rank and not payload.apply_immediately:
            await db.execute(
                text(
                    """
                    INSERT INTO public.subscription_events (
                        subscription_id, user_id, event_type, from_status, to_status,
                        actor_id, actor_type, reason, metadata
                    )
                    VALUES (
                        :sid, CAST(:uid AS UUID), 'downgrade_scheduled', :st, :st,
                        CAST(:uid AS UUID), 'user', :reason, CAST(:meta AS JSONB)
                    )
                    """
                ),
                {
                    "sid": current_sub["id"],
                    "uid": user_id,
                    "st": current_sub["status"],
                    "reason": f"Scheduled downgrade from {cur_code} to {target_code} ({payload.target_billing_period}) at period end",
                    "meta": json.dumps(
                        {
                            "from_plan": cur_code,
                            "to_plan": target_code,
                            "to_billing_period": payload.target_billing_period,
                            "effective_at": current_sub.get("ends_at"),
                        }
                    ),
                },
            )
            await db.commit()
            return {
                "scheduled": True,
                "message": (
                    f"Your plan will change to {target_code.capitalize()} ({payload.target_billing_period.capitalize()}) "
                    f"at the end of your current billing cycle ({current_sub.get('ends_at')}). "
                    f"You retain all {cur_code.capitalize()} benefits until then."
                ),
                "effective_at": current_sub.get("ends_at"),
            }

        # Calculate proration credit if same currency and remaining time exists
        if str(current_sub.get("currency", "UGX")).upper() == payload.currency.upper():
            starts_str = current_sub.get("starts_at")
            ends_str = current_sub.get("ends_at")
            paid_amt = to_decimal(current_sub.get("final_amount"), "0")
            if starts_str and ends_str and paid_amt > Decimal("0"):
                try:
                    starts_dt = datetime.fromisoformat(starts_str)
                    ends_dt = datetime.fromisoformat(ends_str)
                    total_sec = Decimal(str(max(1.0, (ends_dt - starts_dt).total_seconds())))
                    rem_sec = Decimal(str(max(0.0, (ends_dt - now).total_seconds())))
                    if rem_sec > Decimal("0") and rem_sec <= total_sec:
                        raw_credit = paid_amt * (rem_sec / total_sec)
                        proration_credit = round_currency(raw_credit, payload.currency)
                except Exception:
                    proration_credit = Decimal("0")

    try:
        checkout_res = await initialize_subscription_checkout(
            db=db,
            user_id=user_id,
            user_email=email,
            user_name=name,
            tier_identifier=target_code,
            billing_period=payload.target_billing_period,
            currency=payload.currency,
            payment_method=payload.payment_method,
            phone_number=payload.phone_number,
            promo_code=payload.promo_code,
            proration_credit=proration_credit,
        )
        checkout_res["proration_credit_applied"] = str(proration_credit)
        return checkout_res
    except ValueError as err:
        raise HTTPException(status_code=400, detail=str(err)) from err


@router.post("/cancel")
@router.post("/subscriptions/cancel")
async def cancel_my_subscription(
    payload: Optional[CancelSubscriptionRequest] = Body(None),
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Cancels auto-renewal at the end of the current paid period (`cancelled_at_period_end`),
    preserving user access until `ends_at`.
    """
    user_id = str(user.get("sub"))
    reason = (payload.reason if payload and payload.reason else "User cancelled auto-renewal")
    query = await db.execute(
        text(
            """
            SELECT id, status, ends_at, plan_code, billing_period
            FROM public.user_subscriptions
            WHERE user_id::text = :uid
              AND status IN ('active', 'trial', 'grace_period')
            ORDER BY ends_at DESC NULLS LAST, id DESC
            LIMIT 1
            """
        ),
        {"uid": user_id},
    )
    sub = query.first()
    if not sub:
        raise HTTPException(status_code=400, detail="No active subscription found to cancel")

    sub_id, prev_status, ends_at, plan_code, billing_period = sub
    new_status = "cancelled" if (payload and payload.immediate) else "cancelled_at_period_end"

    await db.execute(
        text(
            """
            UPDATE public.user_subscriptions
            SET status = :st,
                auto_renew = FALSE,
                cancel_at_period_end = TRUE,
                cancelled_at = NOW(),
                cancellation_reason = :reason,
                updated_at = NOW()
            WHERE id = :id
            """
        ),
        {"st": new_status, "reason": reason, "id": sub_id},
    )
    await db.execute(
        text(
            """
            INSERT INTO public.subscription_events (
                subscription_id, user_id, event_type, from_status, to_status,
                actor_id, actor_type, reason, metadata
            )
            VALUES (
                :sid, CAST(:uid AS UUID), 'subscription_cancelled', :fst, :tst,
                CAST(:uid AS UUID), 'user', :reason, CAST(:meta AS JSONB)
            )
            """
        ),
        {
            "sid": sub_id,
            "uid": user_id,
            "fst": prev_status,
            "tst": new_status,
            "reason": reason,
            "meta": json.dumps(
                {
                    "plan_code": plan_code,
                    "billing_period": billing_period,
                    "access_until": ends_at.isoformat() if ends_at else None,
                }
            ),
        },
    )
    await db.commit()
    return {
        "success": True,
        "status": new_status,
        "access_until": ends_at.isoformat() if ends_at else None,
        "message": (
            f"Auto-renewal has been cancelled. Your {plan_code or 'subscription'} benefits remain active until "
            f"{ends_at.strftime('%b %d, %Y') if ends_at else 'the end of your billing period'}."
        ),
    }


@router.post("/reactivate")
@router.post("/renew")
async def reactivate_or_renew_subscription(
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Re-enables auto-renewal on a `cancelled_at_period_end` subscription if still within its paid period.
    """
    user_id = str(user.get("sub"))
    res = await db.execute(
        text(
            """
            SELECT id, status, ends_at, plan_code, payment_method_type
            FROM public.user_subscriptions
            WHERE user_id::text = :uid
            ORDER BY ends_at DESC NULLS LAST, id DESC
            LIMIT 1
            """
        ),
        {"uid": user_id},
    )
    row = res.first()
    if not row:
        raise HTTPException(status_code=404, detail="No subscription record found")

    sub_id, status_str, ends_at, plan_code, pm_type = row
    now = datetime.now(timezone.utc)

    if status_str == "cancelled_at_period_end" and ends_at and ends_at > now:
        supports_auto = pm_type in ("visa", "mastercard", "card")
        await db.execute(
            text(
                """
                UPDATE public.user_subscriptions
                SET status = 'active',
                    cancel_at_period_end = FALSE,
                    auto_renew = :ar,
                    updated_at = NOW()
                WHERE id = :id
                """
            ),
            {"ar": supports_auto, "id": sub_id},
        )
        await db.execute(
            text(
                """
                INSERT INTO public.subscription_events (
                    subscription_id, user_id, event_type, from_status, to_status,
                    actor_id, actor_type, reason
                )
                VALUES (
                    :sid, CAST(:uid AS UUID), 'subscription_reactivated',
                    'cancelled_at_period_end', 'active', CAST(:uid AS UUID), 'user',
                    'User reactivated subscription before period end'
                )
                """
            ),
            {"sid": sub_id, "uid": user_id},
        )
        await db.commit()
        return {
            "success": True,
            "status": "active",
            "ends_at": ends_at.isoformat(),
            "message": f"Your {plan_code or 'subscription'} has been reactivated!",
        }

    raise HTTPException(
        status_code=400,
        detail="Your previous billing period has ended. Please initiate a renewal checkout to continue.",
    )


# ── 6. Billing History, Invoices, Payment Methods & Refunds ──────────────────


@router.get("/billing/history")
async def get_my_billing_history(
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Returns the user's real payment transaction history from `public.payment_transactions`.
    """
    if user is None:
        return {"transactions": [], "total": 0}
    raw_sub = user.get("sub")
    if not raw_sub:
        return {"transactions": [], "total": 0}
    user_id = str(raw_sub)
    res = await db.execute(
        text(
            """
            SELECT id, tx_ref, provider, payment_method_type, plan_code, billing_period,
                   amount, original_amount, discount_amount, currency, status,
                   provider_tx_id, phone_number_masked, failure_reason,
                   created_at, verified_at
            FROM public.payment_transactions
            WHERE user_id::text = :uid
            ORDER BY created_at DESC
            LIMIT 50
            """
        ),
        {"uid": user_id},
    )
    items = []
    for r in res.fetchall():
        amt = to_decimal(r[6], "0")
        cur = str(r[9] or "UGX")
        items.append(
            {
                "id": int(r[0]),
                "tx_ref": r[1],
                "provider": r[2],
                "payment_method_type": r[3] or r[2],
                "plan_code": r[4] or "SILVER",
                "billing_period": r[5] or "monthly",
                "amount": str(amt),
                "amount_numeric": float(amt),
                "formatted_amount": format_currency(amt, cur),
                "original_amount": str(to_decimal(r[7], str(amt))),
                "discount_amount": str(to_decimal(r[8], "0")),
                "currency": cur,
                "status": r[10],
                "provider_tx_id": r[11],
                "phone_number_masked": r[12],
                "failure_reason": r[13],
                "created_at": r[14].isoformat() if r[14] else None,
                "verified_at": r[15].isoformat() if r[15] else None,
            }
        )
    return {"transactions": items, "total": len(items)}


@router.get("/billing/invoices")
async def list_my_invoices(
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Retrieves real invoices and payment receipts for the authenticated user from `public.invoices`.
    Never returns hardcoded fake invoices.
    """
    if user is None:
        return {"invoices": [], "mock_fallback": False}
    raw_sub = user.get("sub")
    if not raw_sub:
        return {"invoices": [], "mock_fallback": False}
    user_id = str(raw_sub)
    res = await db.execute(
        text(
            """
            SELECT id, invoice_number, subscription_id, payment_transaction_id,
                   plan_code, plan_name, billing_period, currency,
                   subtotal, discount_amount, tax_amount, total_amount,
                   payment_method, provider, tx_ref, provider_tx_id,
                   status, line_items, issued_at, paid_at
            FROM public.invoices
            WHERE user_id::text = :uid
            ORDER BY issued_at DESC
            LIMIT 50
            """
        ),
        {"uid": user_id},
    )
    invoices = []
    for r in res.fetchall():
        tot = to_decimal(r[11], "0")
        cur = str(r[7] or "UGX")
        invoices.append(
            {
                "id": int(r[0]),
                "invoice_number": r[1],
                "subscription_id": int(r[2]) if r[2] else None,
                "payment_transaction_id": int(r[3]) if r[3] else None,
                "plan_code": r[4],
                "plan_name": r[5],
                "billing_period": r[6],
                "currency": cur,
                "subtotal": str(r[8]),
                "discount_amount": str(r[9]),
                "tax_amount": str(r[10]),
                "total_amount": str(tot),
                "amount_due": float(tot),
                "formatted_total": format_currency(tot, cur),
                "payment_method": r[12],
                "provider": r[13],
                "tx_ref": r[14],
                "provider_tx_id": r[15],
                "status": r[16],
                "line_items": r[17] if isinstance(r[17], list) else [],
                "issued_at": r[18].isoformat() if r[18] else None,
                "paid_at": r[19].isoformat() if r[19] else None,
                "created": int(r[18].timestamp()) if r[18] else 0,
            }
        )
    return {"invoices": invoices, "mock_fallback": False}


@router.get("/billing/payment-methods")
async def list_my_saved_payment_methods(
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Lists the user's saved payment methods (masked Mobile Money numbers and tokenized cards).
    """
    if user is None:
        return {"payment_methods": []}
    raw_sub = user.get("sub")
    if not raw_sub:
        return {"payment_methods": []}
    user_id = str(raw_sub)
    res = await db.execute(
        text(
            """
            SELECT id, provider, method_type, label, masked_identifier,
                   currency, supports_auto_renew, is_default, created_at
            FROM public.payment_methods
            WHERE user_id::text = :uid AND is_active = TRUE
            ORDER BY is_default DESC, created_at DESC
            """
        ),
        {"uid": user_id},
    )
    methods = [
        {
            "id": int(r[0]),
            "provider": r[1],
            "method_type": r[2],
            "label": r[3],
            "masked_identifier": r[4],
            "currency": r[5],
            "supports_auto_renew": bool(r[6]),
            "is_default": bool(r[7]),
            "created_at": r[8].isoformat() if r[8] else None,
        }
        for r in res.fetchall()
    ]
    return {"payment_methods": methods}


@router.delete("/billing/payment-methods/{method_id}")
async def remove_saved_payment_method(
    method_id: int,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    user_id = str(user.get("sub"))
    await db.execute(
        text(
            """
            UPDATE public.payment_methods
            SET is_active = FALSE, is_default = FALSE, updated_at = NOW()
            WHERE id = :mid AND user_id::text = :uid
            """
        ),
        {"mid": method_id, "uid": user_id},
    )
    await db.commit()
    return {"success": True, "message": "Payment method removed"}


@router.post("/billing/refund-request")
async def request_refund(
    payload: RefundRequestCreate,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Submits a customer refund request linked to a completed payment transaction.
    """
    user_id = str(user.get("sub"))
    tx_res = await db.execute(
        text(
            """
            SELECT id, amount, currency, provider, status
            FROM public.payment_transactions
            WHERE id = :txid AND user_id::text = :uid
            LIMIT 1
            """
        ),
        {"txid": payload.payment_transaction_id, "uid": user_id},
    )
    tx_row = tx_res.first()
    if not tx_row:
        raise HTTPException(status_code=404, detail="Payment transaction not found")
    if str(tx_row[4]) != "completed":
        raise HTTPException(status_code=400, detail="Only completed payments are eligible for a refund request")

    existing_ref = await db.execute(
        text(
            "SELECT id, status FROM public.refunds WHERE payment_transaction_id = :txid AND status IN ('requested', 'under_review', 'processing', 'completed') LIMIT 1"
        ),
        {"txid": payload.payment_transaction_id},
    )
    if existing_ref.first():
        raise HTTPException(status_code=400, detail="A refund request has already been submitted for this transaction")

    inv_res = await db.execute(
        text("SELECT id FROM public.invoices WHERE payment_transaction_id = :txid LIMIT 1"),
        {"txid": payload.payment_transaction_id},
    )
    inv_row = inv_res.first()

    ins = await db.execute(
        text(
            """
            INSERT INTO public.refunds (
                payment_transaction_id, invoice_id, user_id, amount, currency,
                reason, status, provider
            )
            VALUES (
                :txid, :invid, CAST(:uid AS UUID), :amt, :cur,
                :reason, 'requested', :prov
            )
            RETURNING id, requested_at
            """
        ),
        {
            "txid": payload.payment_transaction_id,
            "invid": inv_row[0] if inv_row else None,
            "uid": user_id,
            "amt": tx_row[1],
            "cur": tx_row[2],
            "reason": payload.reason.strip(),
            "prov": tx_row[3],
        },
    )
    ref_row = ins.first()
    await db.commit()
    return {
        "success": True,
        "refund_id": int(ref_row[0]) if ref_row else 0,
        "status": "requested",
        "requested_at": ref_row[1].isoformat() if ref_row and ref_row[1] else None,
        "message": "Your refund request has been submitted for administrator review.",
    }


@router.get("/billing/refunds")
async def list_my_refund_requests(
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    if user is None:
        return {"refunds": []}
    raw_sub = user.get("sub")
    if not raw_sub:
        return {"refunds": []}
    user_id = str(raw_sub)
    res = await db.execute(
        text(
            """
            SELECT r.id, r.payment_transaction_id, r.amount, r.currency, r.reason,
                   r.status, r.provider, r.admin_notes, r.requested_at, r.processed_at,
                   pt.tx_ref, pt.plan_code
            FROM public.refunds r
            LEFT JOIN public.payment_transactions pt ON pt.id = r.payment_transaction_id
            WHERE r.user_id::text = :uid
            ORDER BY r.requested_at DESC
            """
        ),
        {"uid": user_id},
    )
    items = [
        {
            "id": int(r[0]),
            "payment_transaction_id": int(r[1]),
            "amount": str(r[2]),
            "formatted_amount": format_currency(to_decimal(r[2], "0"), str(r[3] or "UGX")),
            "currency": r[3],
            "reason": r[4],
            "status": r[5],
            "provider": r[6],
            "admin_notes": r[7],
            "requested_at": r[8].isoformat() if r[8] else None,
            "processed_at": r[9].isoformat() if r[9] else None,
            "tx_ref": r[10],
            "plan_code": r[11],
        }
        for r in res.fetchall()
    ]
    return {"refunds": items}


# ── 7. Device Management & Concurrent Playback Authorization ─────────────────


@router.get("/devices")
async def list_my_registered_devices(
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    if user is None:
        return {"devices": [], "active_count": 0, "max_registered_devices": 2, "effective_tier": "FREE"}
    raw_sub = user.get("sub")
    if not raw_sub:
        return {"devices": [], "active_count": 0, "max_registered_devices": 2, "effective_tier": "FREE"}
    user_id = str(raw_sub)
    ent_state = await resolve_user_entitlements(db, user_id)
    res = await db.execute(
        text(
            """
            SELECT id, device_key, device_name, device_type, platform,
                   app_version, last_ip, registered_at, last_active_at
            FROM public.registered_devices
            WHERE user_id::text = :uid AND is_revoked = FALSE
            ORDER BY last_active_at DESC
            """
        ),
        {"uid": user_id},
    )
    devices = [
        {
            "id": str(r[0]),
            "device_key": r[1],
            "device_name": r[2],
            "device_type": r[3],
            "platform": r[4],
            "app_version": r[5],
            "last_ip": r[6],
            "registered_at": r[7].isoformat() if r[7] else None,
            "last_active_at": r[8].isoformat() if r[8] else None,
        }
        for r in res.fetchall()
    ]
    return {
        "devices": devices,
        "active_count": len(devices),
        "max_registered_devices": ent_state["entitlements"]["max_registered_devices"],
        "effective_tier": ent_state["effective_tier"],
    }


@router.post("/devices/register")
async def register_user_device(
    payload: DeviceRegisterRequest,
    request: Request,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    user_id = str(user.get("sub"))
    req_client = request.client
    client_ip = req_client.host if req_client is not None else None
    try:
        return await register_or_touch_device(
            db=db,
            user_id=user_id,
            device_key=payload.device_key,
            device_name=payload.device_name,
            device_type=payload.device_type,
            platform=payload.platform,
            app_version=payload.app_version,
            last_ip=client_ip,
        )
    except PermissionError as err:
        raise HTTPException(status_code=403, detail=str(err)) from err


@router.delete("/devices/{device_id}")
async def remove_registered_device(
    device_id: str,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    user_id = str(user.get("sub"))
    await db.execute(
        text(
            """
            UPDATE public.registered_devices
            SET is_revoked = TRUE
            WHERE id::text = :did AND user_id::text = :uid
            """
        ),
        {"did": device_id, "uid": user_id},
    )
    await db.execute(
        text(
            """
            UPDATE public.playback_sessions
            SET is_active = FALSE
            WHERE device_id::text = :did AND user_id::text = :uid
            """
        ),
        {"did": device_id, "uid": user_id},
    )
    await db.commit()
    return {"success": True, "message": "Device removed and active sessions terminated"}


@router.post("/playback/authorize")
async def authorize_playback_endpoint(
    payload: PlaybackAuthorizeRequest,
    request: Request,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Enforces content access tier, max_registered_devices, max_concurrent_streams,
    and max_stream_quality before playback starts.
    """
    user_id = str(user.get("sub"))
    req_client = request.client
    client_ip = req_client.host if req_client is not None else None
    try:
        return await authorize_playback_lease(
            db=db,
            user_id=user_id,
            content_type=payload.content_type,
            content_id=payload.content_id,
            device_key=payload.device_key,
            device_name=payload.device_name,
            device_type=payload.device_type,
            platform=payload.platform,
            requested_quality=payload.requested_quality,
            client_ip=client_ip,
        )
    except PermissionError as err:
        raise HTTPException(status_code=403, detail=str(err)) from err


@router.post("/playback/heartbeat")
async def playback_heartbeat_endpoint(
    payload: PlaybackHeartbeatRequest,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    user_id = str(user.get("sub"))
    res = await db.execute(
        text(
            """
            UPDATE public.playback_sessions
            SET last_heartbeat_at = NOW(),
                expires_at = NOW() + INTERVAL '2 minutes'
            WHERE session_id::text = :sid AND user_id::text = :uid AND is_active = TRUE
            RETURNING expires_at
            """
        ),
        {"sid": payload.session_id, "uid": user_id},
    )
    row = res.first()
    await db.commit()
    if not row:
        raise HTTPException(status_code=404, detail="Playback lease expired or terminated")
    return {"active": True, "expires_at": row[0].isoformat()}


@router.post("/playback/stop")
async def stop_playback_endpoint(
    payload: PlaybackHeartbeatRequest,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    user_id = str(user.get("sub"))
    await db.execute(
        text(
            """
            UPDATE public.playback_sessions
            SET is_active = FALSE
            WHERE session_id::text = :sid AND user_id::text = :uid
            """
        ),
        {"sid": payload.session_id, "uid": user_id},
    )
    await db.commit()
    return {"stopped": True}


@router.get("/verify-access/{movie_id}")
async def verify_movie_access_endpoint(
    movie_id: str,
    content_type: str = Query("movie"),
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    user_id = user.get("sub") if user else None
    return await verify_content_access(db, user_id, content_type=content_type, content_id=movie_id)


# ── 8. Coupon Validation & Global Free-Access Status ─────────────────────────


@router.get("/coupon/validate")
async def validate_coupon(
    code: str,
    plan: str = Query("SILVER"),
    billing_period: str = Query("monthly"),
    currency: str = Query("UGX"),
    amount: Decimal = Query(Decimal("27900")),
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Validates promotion / coupon codes against `public.promotions`.
    """
    user_id = user.get("sub") if user else None
    try:
        res = await validate_and_apply_promotion(
            db=db,
            promo_code=code,
            tier_code=plan,
            billing_period=billing_period,
            currency=currency,
            subtotal_amount=amount,
            user_id=user_id,
        )
        return {
            "valid": res["applied"],
            "code": res["code"],
            "name": res.get("name"),
            "discount_type": res.get("discount_type"),
            "discount_value": res.get("discount_value"),
            "discount_percent": float(res["discount_value"]) if res.get("discount_type") == "percentage" else 0.0,
            "discount_amount": str(res["discount_amount"]),
            "final_amount": str(res["final_amount"]),
            "free_trial_days": res["free_trial_days"],
            "message": res["message"],
        }
    except ValueError as err:
        raise HTTPException(status_code=400, detail=str(err)) from err


@router.get("/feature-flag/global-bypass")
async def check_global_bypass_status(db: AsyncSession = Depends(get_db)):
    """
    Queries `public.global_access_policies` (and legacy `feature_flags`) for global free-access mode.
    """
    try:
        res = await db.execute(
            text(
                """
                SELECT free_access_enabled, effective_tier_code, eligible_user_segment,
                       starts_at, ends_at, pause_new_billing, banner_message, reason
                FROM public.global_access_policies
                WHERE id = 1
                """
            )
        )
        row = res.first()
        if row:
            return {
                "global_bypass": bool(row[0]),
                "free_access_enabled": bool(row[0]),
                "subscriptions_enabled": not bool(row[0]),
                "effective_tier_code": row[1],
                "eligible_user_segment": row[2],
                "starts_at": row[3].isoformat() if row[3] else None,
                "ends_at": row[4].isoformat() if row[4] else None,
                "pause_new_billing": bool(row[5]),
                "banner_message": row[6],
                "reason": row[7],
            }
    except Exception:
        pass
    return {"global_bypass": False, "free_access_enabled": False, "subscriptions_enabled": True}


@router.post("/feature-flag/global-bypass", dependencies=[Depends(RoleChecker(["super_admin", "admin"]))])
async def toggle_global_bypass(
    enable: bool,
    effective_tier_code: str = Query("GOLD"),
    reason: str = Query("Administrator toggled global free-access mode"),
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    admin_id = user.get("sub")
    await db.execute(
        text(
            """
            UPDATE public.global_access_policies
            SET free_access_enabled = :en,
                effective_tier_code = :tier,
                reason = :reason,
                updated_by = (SELECT id FROM auth.users WHERE id::text = :aid LIMIT 1),
                updated_at = NOW()
            WHERE id = 1
            """
        ),
        {
            "en": enable,
            "tier": effective_tier_code.upper(),
            "reason": reason,
            "aid": str(admin_id),
        },
    )
    await db.commit()
    return {"success": True, "global_bypass_active": enable, "effective_tier_code": effective_tier_code.upper()}


# ── 9. Decoupled Capability Check & Household Profiles (Family / Multi-Profile) ─


class HouseholdProfileCreateRequest(BaseModel):
    display_name: str = Field(..., min_length=1, max_length=60)
    avatar_url: Optional[str] = None
    is_kids: bool = False
    age_rating_cap: str = Field(default="18+", max_length=16)
    preferred_language: str = Field(default="en", max_length=12)


@router.get("/check")
@router.get("/capability")
async def check_entitlement_capability(
    capability: str = Query(..., description="Capability key e.g. can_download, can_watch_premium_movies, ad_free, multiple_profiles"),
    user: Optional[dict] = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Decoupled entitlement verification: evaluates a capability flag/quota directly
    from the user's resolved entitlements without hardcoding package names.
    """
    user_id = str(user.get("sub")) if user and user.get("sub") else None
    state = await resolve_user_entitlements(db, user_id)
    ent = state.get("entitlements") or {}
    allowed = has_entitlement_capability(ent, capability)
    return {
        "capability": capability,
        "allowed": allowed,
        "effective_tier": state.get("effective_tier", "FREE"),
        "entitlements": ent,
    }


@router.get("/profiles")
async def list_household_profiles(
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Lists individual household profiles for the account alongside resolved max_profiles quota."""
    user_id = str(user.get("sub"))
    state = await resolve_user_entitlements(db, user_id)
    ent = state.get("entitlements") or {}
    max_profiles = int(ent.get("max_profiles") or 1)
    rows = []
    try:
        res = await db.execute(
            text(
                """
                SELECT id::text, display_name, avatar_url, is_kids, age_rating_cap,
                       preferred_language, is_primary, created_at
                FROM public.household_profiles
                WHERE owner_user_id = CAST(:uid AS uuid)
                ORDER BY is_primary DESC, created_at ASC
                """
            ),
            {"uid": user_id},
        )
        rows = [
            {
                "id": r[0],
                "display_name": r[1],
                "avatar_url": r[2],
                "is_kids": bool(r[3]),
                "age_rating_cap": r[4],
                "preferred_language": r[5],
                "is_primary": bool(r[6]),
                "created_at": r[7].isoformat() if r[7] else None,
            }
            for r in res.fetchall()
        ]
    except Exception:
        await db.rollback()
    return {
        "profiles": rows,
        "active_count": len(rows),
        "max_profiles": max_profiles,
        "can_add_more": len(rows) < max_profiles,
        "effective_tier": state.get("effective_tier", "FREE"),
    }


@router.post("/profiles")
async def create_household_profile(
    payload: HouseholdProfileCreateRequest,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Creates an individual household profile, strictly enforcing resolved entitlements.max_profiles."""
    user_id = str(user.get("sub"))
    state = await resolve_user_entitlements(db, user_id)
    ent = state.get("entitlements") or {}
    max_profiles = int(ent.get("max_profiles") or 1)

    cnt_res = await db.execute(
        text("SELECT COUNT(*) FROM public.household_profiles WHERE owner_user_id = CAST(:uid AS uuid)"),
        {"uid": user_id},
    )
    current_count = int(cnt_res.scalar() or 0)
    if current_count >= max_profiles:
        raise HTTPException(
            status_code=403,
            detail=f"Your current entitlements allow up to {max_profiles} profile(s). Upgrade to a multi-profile package (such as Family) to add more.",
        )

    age_cap = "PG" if payload.is_kids and payload.age_rating_cap == "18+" else payload.age_rating_cap
    ins = await db.execute(
        text(
            """
            INSERT INTO public.household_profiles (
                owner_user_id, display_name, avatar_url, is_kids,
                age_rating_cap, preferred_language, is_primary
            )
            VALUES (
                CAST(:uid AS uuid), :name, :avatar, :kids,
                :age, :lang, :primary
            )
            RETURNING id::text, created_at
            """
        ),
        {
            "uid": user_id,
            "name": payload.display_name.strip(),
            "avatar": payload.avatar_url,
            "kids": payload.is_kids,
            "age": age_cap,
            "lang": payload.preferred_language,
            "primary": current_count == 0,
        },
    )
    row = ins.first()
    await db.commit()
    return {
        "ok": True,
        "profile": {
            "id": row[0] if row else None,
            "display_name": payload.display_name.strip(),
            "avatar_url": payload.avatar_url,
            "is_kids": payload.is_kids,
            "age_rating_cap": age_cap,
            "preferred_language": payload.preferred_language,
            "is_primary": current_count == 0,
            "created_at": row[1].isoformat() if row and row[1] else None,
        },
        "max_profiles": max_profiles,
    }


@router.delete("/profiles/{profile_id}")
async def delete_household_profile(
    profile_id: str,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Deletes a non-primary household profile owned by the authenticated user."""
    user_id = str(user.get("sub"))
    res = await db.execute(
        text(
            """
            DELETE FROM public.household_profiles
            WHERE id::text = :pid AND owner_user_id = CAST(:uid AS uuid) AND is_primary = FALSE
            RETURNING id::text
            """
        ),
        {"pid": profile_id, "uid": user_id},
    )
    if not res.first():
        raise HTTPException(status_code=404, detail="Profile not found or cannot delete primary account profile")
    await db.commit()
    return {"ok": True, "deleted_id": profile_id}

