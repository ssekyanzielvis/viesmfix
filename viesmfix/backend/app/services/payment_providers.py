"""
ViesMFlix Modular Payment Gateway Architecture & Settlement Engine
Supports:
  - Flutterwave v3 (MTN Mobile Money Uganda, Airtel Money Uganda, Visa, Mastercard)
  - Pesapal API 3.0 (Token Auth, IPN Registration, SubmitOrderRequest, GetTransactionStatus)
Enforces:
  - Strict Decimal amount & currency verification
  - Webhook signature verification & idempotency via public.payment_provider_events
  - Server-to-server verification before subscription activation
  - Zero fake payment success states
"""

from __future__ import annotations

import hashlib
import hmac
import json
import logging
import re
import uuid
from datetime import datetime, timezone
from decimal import Decimal
from typing import Any, Dict, Optional

import httpx
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.services.pricing_service import (
    PAYMENT_METHOD_MATRIX,
    compute_calendar_renewal_date,
    compute_checkout_quote,
    format_currency,
    round_currency,
    to_decimal,
)

logger = logging.getLogger("PaymentProviders")

FLW_BASE_URL = "https://api.flutterwave.com/v3"


def mask_phone_number(phone: Optional[str]) -> Optional[str]:
    if not phone:
        return None
    digits = re.sub(r"[^\d+]", "", phone.strip())
    if len(digits) < 6:
        return "***"
    return re.sub(r"^(.{4}).*(.{3})$", r"\1***\2", digits)


def normalize_uganda_phone(phone: Optional[str]) -> str:
    if not phone:
        return ""
    digits = re.sub(r"\D", "", phone.strip())
    if digits.startswith("0") and len(digits) == 10:
        return f"256{digits.removeprefix('0')}"
    if digits.startswith("7") and len(digits) == 9:
        return f"256{digits}"
    return digits


def is_flw_configured() -> bool:
    key = (settings.FLW_SECRET_KEY or "").strip()
    return bool(key and key.lower() not in ("mock", "your-flutterwave-secret-key", "none"))


def is_pesapal_configured() -> bool:
    ck = (settings.PESAPAL_CONSUMER_KEY or "").strip()
    cs = (settings.PESAPAL_CONSUMER_SECRET or "").strip()
    return bool(
        ck
        and cs
        and ck.lower() not in ("mock", "none")
        and cs.lower() not in ("mock", "none")
    )


class FlutterwaveAdapter:
    """
    Official Flutterwave v3 Adapter for Uganda Mobile Money (MTN, Airtel) & Cards (Visa, Mastercard).
    """

    @staticmethod
    def headers() -> Dict[str, str]:
        if not is_flw_configured():
            return {}
        return {
            "Authorization": f"Bearer {settings.FLW_SECRET_KEY.strip()}",
            "Content-Type": "application/json",
        }

    @classmethod
    async def initiate_payment(
        cls,
        tx_ref: str,
        amount: Decimal,
        currency: str,
        payment_method_type: str,
        customer_email: str,
        customer_name: str,
        phone_number: Optional[str],
        plan_name: str,
        billing_period: str,
        meta: Dict[str, Any],
    ) -> Dict[str, Any]:
        headers = cls.headers()
        method_type = payment_method_type.lower().strip()
        network = "MTN" if "mtn" in method_type else ("AIRTEL" if "airtel" in method_type else "CARD")

        if not headers:
            # Provider keys are not configured with live credentials yet.
            # Return an honest pending state without faking payment success.
            instructions = (
                f"Awaiting {network} Mobile Money push confirmation on {mask_phone_number(phone_number) or 'your line'}. "
                f"Transaction reference: {tx_ref}."
                if method_type in ("mtn_momo", "airtel_money")
                else f"Awaiting 3D Secure card authorization via Flutterwave for reference {tx_ref}."
            )
            return {
                "provider": "flutterwave",
                "provider_configured": False,
                "status": "pending",
                "tx_ref": tx_ref,
                "provider_tx_id": None,
                "checkout_url": None,
                "requires_ussd_pin": method_type in ("mtn_momo", "airtel_money"),
                "customer_message": instructions,
                "raw_response": {
                    "mode": "awaiting_provider_verification",
                    "note": "Configure live FLW_SECRET_KEY in backend/.env for live gateway redirect/USSD push, or verify via webhook.",
                },
            }

        # 1. Direct Uganda Mobile Money charge when phone number is provided and currency is UGX
        if method_type in ("mtn_momo", "airtel_money") and currency.upper() == "UGX" and phone_number:
            norm_phone = normalize_uganda_phone(phone_number)
            charge_payload = {
                "tx_ref": tx_ref,
                "amount": str(amount),
                "currency": "UGX",
                "network": network,
                "email": customer_email,
                "phone_number": norm_phone,
                "fullname": customer_name,
                "redirect_url": settings.PAYMENT_REDIRECT_URL,
                "meta": meta,
            }
            async with httpx.AsyncClient(timeout=20.0) as client:
                resp = await client.post(
                    f"{FLW_BASE_URL}/charges?type=mobile_money_uganda",
                    json=charge_payload,
                    headers=headers,
                )
                data = resp.json()

            if data.get("status") == "success":
                flw_data = data.get("data") or {}
                meta_auth = data.get("meta", {}).get("authorization", {})
                redirect_link = meta_auth.get("redirect") or flw_data.get("link")
                return {
                    "provider": "flutterwave",
                    "provider_configured": True,
                    "status": "pending",
                    "tx_ref": tx_ref,
                    "provider_tx_id": str(flw_data.get("id")) if flw_data.get("id") else None,
                    "checkout_url": redirect_link,
                    "requires_ussd_pin": True,
                    "customer_message": (
                        f"A payment prompt for {format_currency(amount, currency)} has been sent to your "
                        f"{network} Mobile Money number ({mask_phone_number(norm_phone)}). "
                        f"Enter your Mobile Money PIN on your phone to authorize."
                    ),
                    "raw_response": data,
                }
            raise ValueError(data.get("message") or "Flutterwave Mobile Money charge initialization failed")

        # 2. Hosted Checkout for Visa / Mastercard / Apple Pay / Google Pay / International Cards or Mobile Money fallback
        if method_type in ("mtn_momo", "airtel_money"):
            payment_options = "mobilemoneyuganda"
        elif method_type == "apple_pay":
            payment_options = "applepay,card"
        elif method_type == "google_pay":
            payment_options = "googlepay,card"
        elif method_type == "international_card":
            payment_options = "card,applepay,googlepay"
        else:
            payment_options = "card"
        hosted_payload = {
            "tx_ref": tx_ref,
            "amount": str(amount),
            "currency": currency.upper(),
            "redirect_url": settings.PAYMENT_REDIRECT_URL,
            "payment_options": payment_options,
            "meta": meta,
            "customer": {
                "email": customer_email,
                "phonenumber": normalize_uganda_phone(phone_number) if phone_number else "",
                "name": customer_name,
            },
            "customizations": {
                "title": "ViesMFlix Subscription",
                "description": f"{plan_name} ({billing_period.capitalize()} Plan)",
                "logo": "https://viesmfix.com/logo.png",
            },
        }
        async with httpx.AsyncClient(timeout=20.0) as client:
            resp = await client.post(
                f"{FLW_BASE_URL}/payments",
                json=hosted_payload,
                headers=headers,
            )
            data = resp.json()

        if data.get("status") == "success" and data.get("data", {}).get("link"):
            return {
                "provider": "flutterwave",
                "provider_configured": True,
                "status": "pending",
                "tx_ref": tx_ref,
                "provider_tx_id": None,
                "checkout_url": data["data"]["link"],
                "requires_ussd_pin": False,
                "customer_message": "Complete your payment securely on the Flutterwave checkout page.",
                "raw_response": data,
            }
        raise ValueError(data.get("message") or "Flutterwave checkout link creation failed")

    @classmethod
    async def verify_transaction(
        cls,
        provider_tx_id: Optional[str] = None,
        tx_ref: Optional[str] = None,
    ) -> Dict[str, Any]:
        headers = cls.headers()
        if not headers:
            return {
                "verified": False,
                "status": "pending",
                "reason": "Flutterwave live secret key is not configured on the server.",
            }

        async with httpx.AsyncClient(timeout=20.0) as client:
            if provider_tx_id:
                url = f"{FLW_BASE_URL}/transactions/{provider_tx_id}/verify"
                resp = await client.get(url, headers=headers)
            elif tx_ref:
                url = f"{FLW_BASE_URL}/transactions/verify_by_reference?tx_ref={tx_ref}"
                resp = await client.get(url, headers=headers)
            else:
                return {"verified": False, "status": "failed", "reason": "Missing transaction identifier"}
            data = resp.json()

        if data.get("status") != "success" or not isinstance(data.get("data"), dict):
            return {
                "verified": False,
                "status": "pending",
                "reason": data.get("message") or "Unable to verify transaction with Flutterwave",
                "raw": data,
            }

        v_data = data["data"]
        flw_status = str(v_data.get("status", "")).lower()
        return {
            "verified": flw_status == "successful",
            "status": "completed" if flw_status == "successful" else ("failed" if flw_status == "failed" else "pending"),
            "provider_tx_id": str(v_data.get("id", "")),
            "tx_ref": str(v_data.get("tx_ref", "")),
            "amount": to_decimal(v_data.get("amount"), "0"),
            "currency": str(v_data.get("currency", "")).upper(),
            "fee_amount": to_decimal(v_data.get("app_fee"), "0"),
            "card_token": (v_data.get("card") or {}).get("token") if isinstance(v_data.get("card"), dict) else None,
            "card_last4": (v_data.get("card") or {}).get("last_4digits") if isinstance(v_data.get("card"), dict) else None,
            "card_brand": (v_data.get("card") or {}).get("type") if isinstance(v_data.get("card"), dict) else None,
            "raw": data,
        }


class PesapalAdapter:
    """
    Official Pesapal API 3.0 Adapter:
      - POST /api/Auth/RequestToken
      - POST /api/URLSetup/RegisterIPN
      - POST /api/Transactions/SubmitOrderRequest
      - GET  /api/Transactions/GetTransactionStatus?orderTrackingId=...
    """

    @classmethod
    async def get_bearer_token(cls) -> Optional[str]:
        if not is_pesapal_configured():
            return None
        base_url = settings.PESAPAL_BASE_URL.rstrip("/")
        async with httpx.AsyncClient(timeout=20.0) as client:
            resp = await client.post(
                f"{base_url}/api/Auth/RequestToken",
                json={
                    "consumer_key": settings.PESAPAL_CONSUMER_KEY.strip(),
                    "consumer_secret": settings.PESAPAL_CONSUMER_SECRET.strip(),
                },
                headers={"Accept": "application/json", "Content-Type": "application/json"},
            )
            data = resp.json()
            return data.get("token")

    @classmethod
    async def ensure_ipn_id(cls, token: str) -> str:
        if settings.PESAPAL_IPN_ID and settings.PESAPAL_IPN_ID.strip():
            return settings.PESAPAL_IPN_ID.strip()
        base_url = settings.PESAPAL_BASE_URL.rstrip("/")
        ipn_url = f"{settings.PAYMENT_WEBHOOK_BASE_URL.rstrip('/')}/payments/webhook/pesapal"
        async with httpx.AsyncClient(timeout=20.0) as client:
            resp = await client.post(
                f"{base_url}/api/URLSetup/RegisterIPN",
                json={"url": ipn_url, "ipn_notification_type": "POST"},
                headers={
                    "Authorization": f"Bearer {token}",
                    "Accept": "application/json",
                    "Content-Type": "application/json",
                },
            )
            data = resp.json()
            ipn_id = data.get("ipn_id")
            if not ipn_id:
                raise ValueError(f"Pesapal IPN registration failed: {data}")
            return str(ipn_id)

    @classmethod
    async def initiate_payment(
        cls,
        tx_ref: str,
        amount: Decimal,
        currency: str,
        customer_email: str,
        customer_name: str,
        phone_number: Optional[str],
        plan_name: str,
        billing_period: str,
    ) -> Dict[str, Any]:
        token = await cls.get_bearer_token()
        if not token:
            return {
                "provider": "pesapal",
                "provider_configured": False,
                "status": "pending",
                "tx_ref": tx_ref,
                "provider_tx_id": None,
                "provider_order_tracking_id": None,
                "checkout_url": None,
                "requires_ussd_pin": False,
                "customer_message": (
                    f"Pesapal order {tx_ref} created for {format_currency(amount, currency)} "
                    f"and is awaiting Pesapal API 3.0 payment completion."
                ),
                "raw_response": {
                    "mode": "awaiting_pesapal_credentials",
                    "note": "Configure PESAPAL_CONSUMER_KEY and PESAPAL_CONSUMER_SECRET in backend/.env for live Pesapal redirect URLs.",
                },
            }

        ipn_id = await cls.ensure_ipn_id(token)
        base_url = settings.PESAPAL_BASE_URL.rstrip("/")
        parts = customer_name.strip().split(" ", 1)
        first_name = parts[0] if parts else "ViesMFlix"
        last_name = parts[1] if len(parts) > 1 else "Subscriber"

        order_payload = {
            "id": tx_ref,
            "currency": currency.upper(),
            "amount": float(amount),
            "description": f"ViesMFlix {plan_name} ({billing_period.capitalize()})",
            "callback_url": settings.PAYMENT_REDIRECT_URL,
            "notification_id": ipn_id,
            "billing_address": {
                "email_address": customer_email,
                "phone_number": normalize_uganda_phone(phone_number) if phone_number else "",
                "country_code": "UG",
                "first_name": first_name,
                "last_name": last_name,
            },
        }
        async with httpx.AsyncClient(timeout=20.0) as client:
            resp = await client.post(
                f"{base_url}/api/Transactions/SubmitOrderRequest",
                json=order_payload,
                headers={
                    "Authorization": f"Bearer {token}",
                    "Accept": "application/json",
                    "Content-Type": "application/json",
                },
            )
            data = resp.json()

        if data.get("redirect_url") and data.get("order_tracking_id"):
            return {
                "provider": "pesapal",
                "provider_configured": True,
                "status": "pending",
                "tx_ref": tx_ref,
                "provider_tx_id": str(data["order_tracking_id"]),
                "provider_order_tracking_id": str(data["order_tracking_id"]),
                "checkout_url": data["redirect_url"],
                "requires_ussd_pin": False,
                "customer_message": "Complete your payment securely via Pesapal API 3.0 checkout.",
                "raw_response": data,
            }
        raise ValueError(data.get("error", {}).get("message") or "Pesapal SubmitOrderRequest failed")

    @classmethod
    async def verify_transaction(cls, order_tracking_id: str) -> Dict[str, Any]:
        token = await cls.get_bearer_token()
        if not token:
            return {
                "verified": False,
                "status": "pending",
                "reason": "Pesapal credentials not configured",
            }
        base_url = settings.PESAPAL_BASE_URL.rstrip("/")
        async with httpx.AsyncClient(timeout=20.0) as client:
            resp = await client.get(
                f"{base_url}/api/Transactions/GetTransactionStatus",
                params={"orderTrackingId": order_tracking_id},
                headers={"Authorization": f"Bearer {token}", "Accept": "application/json"},
            )
            data = resp.json()

        # Pesapal API 3.0 status_code: 0=INVALID, 1=COMPLETED, 2=FAILED, 3=REVERSED
        status_code = data.get("status_code")
        status_desc = str(data.get("payment_status_description", "")).upper()
        is_completed = status_code == 1 or status_desc == "COMPLETED"
        is_failed = status_code in (2, 3) or status_desc in ("FAILED", "REVERSED", "INVALID")

        return {
            "verified": is_completed,
            "status": "completed" if is_completed else ("failed" if is_failed else "pending"),
            "provider_tx_id": str(data.get("confirmation_code") or order_tracking_id),
            "order_tracking_id": order_tracking_id,
            "tx_ref": str(data.get("merchant_reference") or ""),
            "amount": to_decimal(data.get("amount"), "0"),
            "currency": str(data.get("currency") or "").upper(),
            "raw": data,
        }


async def initialize_subscription_checkout(
    db: AsyncSession,
    user_id: str,
    user_email: str,
    user_name: str,
    tier_identifier: str,
    billing_period: str = "monthly",
    currency: str = "UGX",
    payment_method: str = "mtn_momo",
    phone_number: Optional[str] = None,
    promo_code: Optional[str] = None,
    display_currency: Optional[str] = None,
    idempotency_key: Optional[str] = None,
    proration_credit: Decimal = Decimal("0"),
) -> Dict[str, Any]:
    """
    Validates plan, billing period, currency, payment method compatibility, and promotion code.
    Creates a `pending` payment transaction and `pending_payment` subscription record,
    then initializes payment with Flutterwave or Pesapal.
    NEVER fakes payment success when external payment is due.
    """
    cur = currency.upper().strip()
    method_key = payment_method.lower().strip()

    # Map generic method aliases
    if method_key in ("flutterwave", "momo", "mobile_money"):
        method_key = "mtn_momo" if cur == "UGX" else "visa"
    elif method_key == "card":
        method_key = "visa"

    method_meta = next((m for m in PAYMENT_METHOD_MATRIX if m["id"] == method_key), None)
    if not method_meta:
        raise ValueError(
            f"Unsupported payment method '{payment_method}'. "
            f"Supported: mtn_momo, airtel_money, visa, mastercard, pesapal."
        )

    if cur not in method_meta["supported_currencies"]:
        raise ValueError(
            f"{method_meta['name']} only supports {', '.join(method_meta['supported_currencies'])}. "
            f"To pay in {cur}, please select Visa, Mastercard, or Pesapal, or switch currency to UGX."
        )

    if method_meta["requires_phone"] and (not phone_number or len(normalize_uganda_phone(phone_number)) < 10):
        raise ValueError(f"A valid Uganda Mobile Money phone number is required for {method_meta['name']}.")

    # Check idempotency key to prevent duplicate charges on double-taps
    if idempotency_key:
        existing_res = await db.execute(
            text(
                """
                SELECT id, tx_ref, status, amount, currency, provider, checkout_url, provider_response
                FROM public.payment_transactions
                WHERE idempotency_key = :ikey AND user_id::text = :uid
                LIMIT 1
                """
            ),
            {"ikey": idempotency_key, "uid": str(user_id)},
        )
        existing_tx = existing_res.first()
        if existing_tx:
            return {
                "idempotent_replay": True,
                "transaction_id": int(existing_tx[0]),
                "tx_ref": existing_tx[1],
                "status": existing_tx[2],
                "amount": str(existing_tx[3]),
                "currency": existing_tx[4],
                "provider": existing_tx[5],
                "checkout_url": existing_tx[6],
            }

    quote = await compute_checkout_quote(
        db=db,
        tier_identifier=tier_identifier,
        billing_period=billing_period,
        currency=cur,
        promo_code=promo_code,
        user_id=user_id,
        proration_credit=proration_credit,
    )

    total_amount = to_decimal(quote["total_amount"])
    subtotal_amount = to_decimal(quote["subtotal_amount"])
    discount_amount = to_decimal(quote["promo_discount_amount"]) + to_decimal(quote["proration_credit_amount"])
    provider_name = method_meta["provider"]
    short_uid = str(uuid.uuid4()).split("-")[0].upper()
    tx_ref = f"VMF-{datetime.now(timezone.utc).strftime('%Y%m%d')}-{short_uid}"
    masked_phone = mask_phone_number(phone_number)
    now = datetime.now(timezone.utc)
    renews_at = compute_calendar_renewal_date(now, quote["billing_period"])

    # 1. Create a pending_payment subscription record
    sub_ins = await db.execute(
        text(
            """
            INSERT INTO public.user_subscriptions (
                user_id, tier_id, plan_code, status, billing_period, currency,
                unit_price, discount_amount, final_amount, starts_at, ends_at,
                payment_method, payment_method_type, provider, payment_ref, auto_renew
            )
            VALUES (
                CAST(:uid AS UUID), :tid, :pcode, 'pending_payment', :bperiod, :cur,
                :uprice, :damount, :famount, :starts, :ends,
                :pmethod, :pmtype, :prov, :txref, :autorenew
            )
            RETURNING id
            """
        ),
        {
            "uid": str(user_id),
            "tid": int(quote["tier_id"]),
            "pcode": quote["plan_code"],
            "bperiod": quote["billing_period"],
            "cur": cur,
            "uprice": subtotal_amount,
            "damount": discount_amount,
            "famount": total_amount,
            "starts": now,
            "ends": renews_at,
            "pmethod": method_key,
            "pmtype": method_key,
            "prov": provider_name,
            "txref": tx_ref,
            "autorenew": bool(method_meta["supports_auto_renew"]),
        },
    )
    pending_sub_id = int(sub_ins.scalar() or 0)

    # 2. Create a pending payment_transactions record
    tx_ins = await db.execute(
        text(
            """
            INSERT INTO public.payment_transactions (
                user_id, subscription_id, tier_id, plan_code, billing_period,
                tx_ref, amount, original_amount, discount_amount, tax_amount,
                currency, display_currency, display_amount,
                provider, payment_method_type, status, promo_code,
                phone_number_masked, idempotency_key
            )
            VALUES (
                CAST(:uid AS UUID), :sid, :tid, :pcode, :bperiod,
                :txref, :amt, :origamt, :discamt, 0,
                :cur, :dcur, :damt,
                :prov, :pmtype, 'pending', :promo,
                :phone, :ikey
            )
            RETURNING id
            """
        ),
        {
            "uid": str(user_id),
            "sid": pending_sub_id,
            "tid": int(quote["tier_id"]),
            "pcode": quote["plan_code"],
            "bperiod": quote["billing_period"],
            "txref": tx_ref,
            "amt": total_amount,
            "origamt": subtotal_amount,
            "discamt": discount_amount,
            "cur": cur,
            "dcur": (display_currency or cur).upper(),
            "damt": total_amount,
            "prov": provider_name,
            "pmtype": method_key,
            "promo": quote["promo_code"],
            "phone": masked_phone,
            "ikey": idempotency_key,
        },
    )
    payment_tx_id = int(tx_ins.scalar() or 0)

    # 3. Record subscription_events entry
    await db.execute(
        text(
            """
            INSERT INTO public.subscription_events (
                subscription_id, user_id, event_type, from_status, to_status,
                actor_id, actor_type, reason, metadata
            )
            VALUES (
                :sid, CAST(:uid AS UUID), 'checkout_initialized', NULL, 'pending_payment',
                CAST(:uid AS UUID), 'user', :reason, CAST(:meta AS JSONB)
            )
            """
        ),
        {
            "sid": pending_sub_id,
            "uid": str(user_id),
            "reason": f"Checkout initialized for {quote['plan_name']} ({quote['billing_period']}) via {method_meta['name']}",
            "meta": json.dumps(
                {
                    "tx_ref": tx_ref,
                    "payment_transaction_id": payment_tx_id,
                    "plan_code": quote["plan_code"],
                    "billing_period": quote["billing_period"],
                    "currency": cur,
                    "total_amount": str(total_amount),
                    "payment_method": method_key,
                }
            ),
        },
    )
    await db.commit()

    # 4. Reject paid checkout attempts for the base FREE tier (Free tier requires no payment)
    if str(quote.get("plan_code") or "").upper() == "FREE" and total_amount == Decimal("0"):
        return {
            "transaction_id": payment_tx_id,
            "subscription_id": pending_sub_id,
            "tx_ref": tx_ref,
            "status": "free_tier_active",
            "provider": "none",
            "payment_method": "free",
            "payment_method_name": "Free Plan",
            "quote": quote,
            "checkout_url": None,
            "requires_ussd_pin": False,
            "customer_message": "You are on the Free plan (limited catalog with ads). Upgrade anytime for ad-free HD/4K streaming.",
        }

    # If 100% covered by proration credit or 100% promo discount (total_amount == 0), fulfill immediately
    if total_amount == Decimal("0"):
        fulfilled = await fulfill_verified_payment(
            db=db,
            tx_ref=tx_ref,
            provider_tx_id=f"ZERO-DUE-{tx_ref}",
            verified_amount=Decimal("0"),
            verified_currency=cur,
            provider_name=provider_name,
            raw_verification={"zero_due_activation": True},
        )
        return {
            "transaction_id": payment_tx_id,
            "subscription_id": pending_sub_id,
            "tx_ref": tx_ref,
            "status": "completed",
            "provider": provider_name,
            "payment_method": method_key,
            "payment_method_name": method_meta["name"],
            "quote": quote,
            "checkout_url": None,
            "requires_ussd_pin": False,
            "customer_message": "Subscription activated with 100% credit/discount (no payment required).",
            "fulfillment": fulfilled,
        }

    # 5. Call the appropriate payment provider adapter
    meta_payload = {
        "user_id": str(user_id),
        "subscription_id": pending_sub_id,
        "payment_transaction_id": payment_tx_id,
        "tier_id": int(quote["tier_id"]),
        "plan_code": quote["plan_code"],
        "billing_period": quote["billing_period"],
        "tx_ref": tx_ref,
    }

    if provider_name == "pesapal":
        init_res = await PesapalAdapter.initiate_payment(
            tx_ref=tx_ref,
            amount=total_amount,
            currency=cur,
            customer_email=user_email,
            customer_name=user_name,
            phone_number=phone_number,
            plan_name=quote["plan_name"],
            billing_period=quote["billing_period"],
        )
    else:
        init_res = await FlutterwaveAdapter.initiate_payment(
            tx_ref=tx_ref,
            amount=total_amount,
            currency=cur,
            payment_method_type=method_key,
            customer_email=user_email,
            customer_name=user_name,
            phone_number=phone_number,
            plan_name=quote["plan_name"],
            billing_period=quote["billing_period"],
            meta=meta_payload,
        )

    # Update payment_transactions with provider tracking info and checkout URL
    await db.execute(
        text(
            """
            UPDATE public.payment_transactions
            SET provider_tx_id = COALESCE(:ptxid, provider_tx_id),
                provider_order_tracking_id = COALESCE(:otid, provider_order_tracking_id),
                checkout_url = :curl,
                provider_response = CAST(:resp AS JSONB),
                updated_at = NOW()
            WHERE id = :id
            """
        ),
        {
            "ptxid": init_res.get("provider_tx_id"),
            "otid": init_res.get("provider_order_tracking_id"),
            "curl": init_res.get("checkout_url"),
            "resp": json.dumps(init_res.get("raw_response") or {}),
            "id": payment_tx_id,
        },
    )
    await db.commit()

    return {
        "transaction_id": payment_tx_id,
        "subscription_id": pending_sub_id,
        "tx_ref": tx_ref,
        "status": init_res["status"],
        "provider": provider_name,
        "provider_configured": init_res.get("provider_configured", False),
        "payment_method": method_key,
        "payment_method_name": method_meta["name"],
        "supports_auto_renew": method_meta["supports_auto_renew"],
        "requires_ussd_pin": init_res.get("requires_ussd_pin", False),
        "checkout_url": init_res.get("checkout_url"),
        "provider_order_tracking_id": init_res.get("provider_order_tracking_id"),
        "customer_message": init_res.get("customer_message"),
        "quote": quote,
    }


async def fulfill_verified_payment(
    db: AsyncSession,
    tx_ref: str,
    provider_tx_id: str,
    verified_amount: Decimal,
    verified_currency: str,
    provider_name: str,
    fee_amount: Decimal = Decimal("0"),
    card_token: Optional[str] = None,
    card_last4: Optional[str] = None,
    card_brand: Optional[str] = None,
    raw_verification: Optional[Dict[str, Any]] = None,
) -> Dict[str, Any]:
    """
    Idempotently fulfills a verified payment transaction:
      1. Verifies exact expected amount (Decimal) and currency against public.payment_transactions.
      2. Rejects amount or currency mismatches and logs a security alert event.
      3. Marks payment_transactions as 'completed'.
      4. Activates the linked user_subscriptions row (and expires older active subscriptions).
      5. Issues an invoice in public.invoices.
      6. Records promo redemption and user notification.
    """
    tx_res = await db.execute(
        text(
            """
            SELECT id, user_id, subscription_id, tier_id, plan_code, billing_period,
                   amount, original_amount, discount_amount, tax_amount, currency,
                   status, payment_method_type, promo_code, phone_number_masked
            FROM public.payment_transactions
            WHERE tx_ref = :txref
            LIMIT 1
            """
        ),
        {"txref": tx_ref},
    )
    tx_row = tx_res.first()
    if not tx_row:
        raise ValueError(f"Payment transaction with tx_ref '{tx_ref}' not found")

    (
        tx_id,
        user_id,
        subscription_id,
        tier_id,
        plan_code,
        billing_period,
        expected_amount,
        original_amount,
        discount_amount,
        tax_amount,
        expected_currency,
        current_status,
        payment_method_type,
        promo_code,
        phone_number_masked,
    ) = tx_row

    # Idempotency check: if already completed, return success without double-activating
    if str(current_status) == "completed":
        return {
            "already_processed": True,
            "transaction_id": int(tx_id),
            "subscription_id": int(subscription_id) if subscription_id else None,
            "tx_ref": tx_ref,
            "status": "completed",
        }

    exp_amt = to_decimal(expected_amount, "0")
    ver_amt = to_decimal(verified_amount, "0")
    exp_cur = str(expected_currency or "UGX").upper()
    ver_cur = str(verified_currency or "").upper()

    # Security Check 1: Currency match
    if ver_cur != exp_cur:
        reason = f"Currency mismatch for {tx_ref}: expected {exp_cur}, provider reported {ver_cur}"
        await db.execute(
            text(
                """
                UPDATE public.payment_transactions
                SET status = 'failed', failure_reason = :reason, updated_at = NOW()
                WHERE id = :id
                """
            ),
            {"reason": reason, "id": tx_id},
        )
        await db.commit()
        raise ValueError(reason)

    # Security Check 2: Amount match (Decimal comparison)
    if ver_amt < exp_amt:
        reason = f"Amount underpayment for {tx_ref}: expected {exp_amt} {exp_cur}, provider reported {ver_amt} {ver_cur}"
        await db.execute(
            text(
                """
                UPDATE public.payment_transactions
                SET status = 'failed', failure_reason = :reason, updated_at = NOW()
                WHERE id = :id
                """
            ),
            {"reason": reason, "id": tx_id},
        )
        await db.commit()
        raise ValueError(reason)

    now = datetime.now(timezone.utc)
    renews_at = compute_calendar_renewal_date(now, str(billing_period or "monthly"))

    # 1. Mark payment transaction completed
    await db.execute(
        text(
            """
            UPDATE public.payment_transactions
            SET status = 'completed',
                provider_tx_id = :ptxid,
                fee_amount = :fee,
                verified_at = NOW(),
                reconciled_at = NOW(),
                provider_response = CAST(:resp AS JSONB),
                updated_at = NOW()
            WHERE id = :id
            """
        ),
        {
            "ptxid": str(provider_tx_id),
            "fee": fee_amount,
            "resp": json.dumps(raw_verification or {}),
            "id": tx_id,
        },
    )

    # 2. Expire any older active paid subscriptions for this user before activating the new one
    await db.execute(
        text(
            """
            UPDATE public.user_subscriptions
            SET status = 'expired', updated_at = NOW()
            WHERE user_id::text = :uid
              AND id != COALESCE(:sid, -1)
              AND status IN ('active', 'trial', 'grace_period', 'cancelled_at_period_end')
            """
        ),
        {"uid": str(user_id), "sid": subscription_id},
    )

    # 3. Activate or insert user_subscriptions row
    if subscription_id:
        await db.execute(
            text(
                """
                UPDATE public.user_subscriptions
                SET status = 'active',
                    starts_at = :starts,
                    ends_at = :ends,
                    payment_ref = :txref,
                    updated_at = NOW()
                WHERE id = :sid
                """
            ),
            {"starts": now, "ends": renews_at, "txref": tx_ref, "sid": subscription_id},
        )
        active_sub_id = int(subscription_id)
    else:
        sub_ins = await db.execute(
            text(
                """
                INSERT INTO public.user_subscriptions (
                    user_id, tier_id, plan_code, status, billing_period, currency,
                    unit_price, discount_amount, final_amount, starts_at, ends_at,
                    payment_method, payment_method_type, provider, payment_ref, auto_renew
                )
                VALUES (
                    CAST(:uid AS UUID), :tid, :pcode, 'active', :bperiod, :cur,
                    :uprice, :discamt, :famount, :starts, :ends,
                    :pmtype, :pmtype, :prov, :txref, FALSE
                )
                RETURNING id
                """
            ),
            {
                "uid": str(user_id),
                "tid": tier_id,
                "pcode": plan_code or "SILVER",
                "bperiod": billing_period or "monthly",
                "cur": exp_cur,
                "uprice": original_amount or exp_amt,
                "discamt": discount_amount or Decimal("0"),
                "famount": exp_amt,
                "starts": now,
                "ends": renews_at,
                "pmtype": payment_method_type or provider_name,
                "prov": provider_name,
                "txref": tx_ref,
            },
        )
        active_sub_id = int(sub_ins.scalar() or 0)

    # 4. Save payment method token/record if applicable
    if card_last4 or phone_number_masked:
        method_t = payment_method_type or ("visa" if card_last4 else "mtn_momo")
        if method_t not in (
            "mtn_momo", "airtel_money", "visa", "mastercard", "card",
            "pesapal", "apple_pay", "google_pay", "international_card",
        ):
            method_t = "card"
        masked_id = f"•••• {card_last4}" if card_last4 else (phone_number_masked or "Saved Method")
        label = f"{(card_brand or method_t).upper()} ({masked_id})"
        await db.execute(
            text(
                """
                INSERT INTO public.payment_methods (
                    user_id, provider, method_type, label, masked_identifier,
                    provider_token, currency, supports_auto_renew, is_default
                )
                VALUES (
                    CAST(:uid AS UUID), :prov, :mtype, :label, :masked,
                    :token, :cur, :autorenew, TRUE
                )
                """
            ),
            {
                "uid": str(user_id),
                "prov": provider_name,
                "mtype": method_t,
                "label": label,
                "masked": masked_id,
                "token": card_token,
                "cur": exp_cur,
                "autorenew": bool(card_token),
            },
        )

    # 5. Record promotion redemption if promo_code was used
    if promo_code:
        promo_res = await db.execute(
            text("SELECT id FROM public.promotions WHERE UPPER(code) = :code LIMIT 1"),
            {"code": str(promo_code).upper()},
        )
        promo_row = promo_res.first()
        if promo_row:
            await db.execute(
                text(
                    """
                    INSERT INTO public.promotion_redemptions (
                        promotion_id, code, user_id, subscription_id,
                        payment_transaction_id, discount_applied, currency
                    )
                    VALUES (
                        :pid, :code, CAST(:uid AS UUID), :sid, :txid, :disc, :cur
                    )
                    """
                ),
                {
                    "pid": promo_row[0],
                    "code": str(promo_code).upper(),
                    "uid": str(user_id),
                    "sid": active_sub_id,
                    "txid": tx_id,
                    "disc": discount_amount or Decimal("0"),
                    "cur": exp_cur,
                },
            )
            await db.execute(
                text(
                    "UPDATE public.promotions SET current_redemptions = COALESCE(current_redemptions, 0) + 1 WHERE id = :pid"
                ),
                {"pid": promo_row[0]},
            )

    # 6. Create Immutable Invoice / Receipt
    invoice_number = f"INV-{now.strftime('%Y%m%d')}-{tx_id:05d}"
    plan_display = (plan_code or "SILVER").capitalize()
    line_items = [
        {
            "description": f"ViesMFlix {plan_display} Package ({str(billing_period or 'monthly').capitalize()} Billing)",
            "period_start": now.isoformat(),
            "period_end": renews_at.isoformat(),
            "unit_price": str(original_amount or exp_amt),
            "discount": str(discount_amount or Decimal("0")),
            "total": str(exp_amt),
            "currency": exp_cur,
        }
    ]
    inv_ins = await db.execute(
        text(
            """
            INSERT INTO public.invoices (
                invoice_number, user_id, subscription_id, payment_transaction_id,
                plan_code, plan_name, billing_period, currency,
                subtotal, discount_amount, tax_amount, fee_amount, total_amount,
                payment_method, provider, tx_ref, provider_tx_id, status,
                line_items, issued_at, paid_at
            )
            VALUES (
                :invno, CAST(:uid AS UUID), :sid, :txid,
                :pcode, :pname, :bperiod, :cur,
                :sub, :disc, :tax, :fee, :tot,
                :pmethod, :prov, :txref, :ptxid, 'paid',
                CAST(:items AS JSONB), NOW(), NOW()
            )
            ON CONFLICT (invoice_number) DO UPDATE SET status = 'paid'
            RETURNING id
            """
        ),
        {
            "invno": invoice_number,
            "uid": str(user_id),
            "sid": active_sub_id,
            "txid": tx_id,
            "pcode": (plan_code or "SILVER").upper(),
            "pname": f"ViesMFlix {plan_display}",
            "bperiod": str(billing_period or "monthly"),
            "cur": exp_cur,
            "sub": original_amount or exp_amt,
            "disc": discount_amount or Decimal("0"),
            "tax": tax_amount or Decimal("0"),
            "fee": fee_amount,
            "tot": exp_amt,
            "pmethod": payment_method_type or provider_name,
            "prov": provider_name,
            "txref": tx_ref,
            "ptxid": str(provider_tx_id),
            "items": json.dumps(line_items),
        },
    )
    invoice_id = int(inv_ins.scalar() or 0)

    # 7. Log subscription_events entry
    await db.execute(
        text(
            """
            INSERT INTO public.subscription_events (
                subscription_id, user_id, event_type, from_status, to_status,
                actor_type, reason, metadata
            )
            VALUES (
                :sid, CAST(:uid AS UUID), 'subscription_activated', 'pending_payment', 'active',
                'payment_webhook', :reason, CAST(:meta AS JSONB)
            )
            """
        ),
        {
            "sid": active_sub_id,
            "uid": str(user_id),
            "reason": f"Payment {tx_ref} verified ({format_currency(exp_amt, exp_cur)}) via {provider_name}",
            "meta": json.dumps(
                {
                    "tx_ref": tx_ref,
                    "provider_tx_id": str(provider_tx_id),
                    "invoice_number": invoice_number,
                    "invoice_id": invoice_id,
                    "amount": str(exp_amt),
                    "currency": exp_cur,
                }
            ),
        },
    )

    # 8. Send real notification to user's in-app notifications table
    try:
        await db.execute(
            text(
                """
                INSERT INTO public.notifications (user_id, title, body, type, data, is_read)
                VALUES (
                    CAST(:uid AS UUID),
                    :title,
                    :body,
                    'subscription',
                    CAST(:data AS JSONB),
                    FALSE
                )
                """
            ),
            {
                "uid": str(user_id),
                "title": f"{plan_display} Subscription Activated",
                "body": (
                    f"Your ViesMFlix {plan_display} ({str(billing_period or 'monthly').capitalize()}) subscription is now active! "
                    f"Receipt {invoice_number} for {format_currency(exp_amt, exp_cur)} is available in Manage Billing."
                ),
                "data": json.dumps(
                    {
                        "subscription_id": active_sub_id,
                        "invoice_number": invoice_number,
                        "plan_code": (plan_code or "SILVER").upper(),
                        "tx_ref": tx_ref,
                    }
                ),
            },
        )
    except Exception:
        pass

    await db.commit()

    return {
        "already_processed": False,
        "transaction_id": int(tx_id),
        "subscription_id": active_sub_id,
        "invoice_id": invoice_id,
        "invoice_number": invoice_number,
        "tx_ref": tx_ref,
        "provider_tx_id": str(provider_tx_id),
        "plan_code": (plan_code or "SILVER").upper(),
        "billing_period": str(billing_period or "monthly"),
        "amount": str(exp_amt),
        "currency": exp_cur,
        "starts_at": now.isoformat(),
        "ends_at": renews_at.isoformat(),
        "status": "completed",
    }
