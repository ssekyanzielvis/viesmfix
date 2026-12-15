"""
ViesMFlix Enterprise Pricing, Billing Period & Currency Engine
Strictly uses Decimal arithmetic (never floating-point) for all monetary calculations.
"""

from __future__ import annotations

import calendar
import json
from datetime import datetime, timedelta, timezone
from decimal import Decimal, ROUND_HALF_UP
from typing import Any, Dict, List, Optional, Tuple

from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession


DEFAULT_BILLING_RULES: Dict[str, Dict[str, Any]] = {
    "daily": {
        "billing_period": "daily",
        "period_days": 1,
        "discount_multiplier": Decimal("1.0000"),
        "discount_percent": Decimal("0.00"),
        "is_enabled": True,
        "label": "Daily",
    },
    "weekly": {
        "billing_period": "weekly",
        "period_days": 7,
        "discount_multiplier": Decimal("0.9500"),
        "discount_percent": Decimal("5.00"),
        "is_enabled": True,
        "label": "Weekly",
    },
    "monthly": {
        "billing_period": "monthly",
        "period_days": 30,
        "discount_multiplier": Decimal("0.9300"),
        "discount_percent": Decimal("7.00"),
        "is_enabled": True,
        "label": "Monthly",
    },
    "yearly": {
        "billing_period": "yearly",
        "period_days": 365,
        "discount_multiplier": Decimal("0.9000"),
        "discount_percent": Decimal("10.00"),
        "is_enabled": True,
        "label": "Yearly",
    },
}

SUPPORTED_CURRENCIES: Dict[str, Dict[str, Any]] = {
    "UGX": {
        "code": "UGX",
        "name": "Ugandan Shilling",
        "symbol": "UGX",
        "decimal_places": 0,
        "rounding_quantum": Decimal("1"),
        "default_exchange_rate_from_ugx": Decimal("1.000000"),
    },
    "USD": {
        "code": "USD",
        "name": "United States Dollar",
        "symbol": "$",
        "decimal_places": 2,
        "rounding_quantum": Decimal("0.01"),
        "default_exchange_rate_from_ugx": Decimal("0.000270"),
    },
}

PAYMENT_METHOD_MATRIX: List[Dict[str, Any]] = [
    {
        "id": "mtn_momo",
        "provider": "flutterwave",
        "method_type": "mtn_momo",
        "network": "MTN",
        "name": "MTN Mobile Money",
        "description": "Instant USSD push prompt to your MTN Uganda & East Africa line",
        "market_region": "uganda_east_africa",
        "supported_currencies": ["UGX"],
        "supports_auto_renew": False,
        "requires_phone": True,
        "icon": "phone_android",
    },
    {
        "id": "airtel_money",
        "provider": "flutterwave",
        "method_type": "airtel_money",
        "network": "AIRTEL",
        "name": "Airtel Money",
        "description": "Instant USSD push prompt to your Airtel Uganda & East Africa line",
        "market_region": "uganda_east_africa",
        "supported_currencies": ["UGX"],
        "supports_auto_renew": False,
        "requires_phone": True,
        "icon": "smartphone",
    },
    {
        "id": "visa",
        "provider": "flutterwave",
        "method_type": "visa",
        "network": "VISA",
        "name": "Visa Card",
        "description": "3D Secure Visa debit or credit card (East Africa & International)",
        "market_region": "both",
        "supported_currencies": ["UGX", "USD"],
        "supports_auto_renew": True,
        "requires_phone": False,
        "icon": "credit_card",
    },
    {
        "id": "mastercard",
        "provider": "flutterwave",
        "method_type": "mastercard",
        "network": "MASTERCARD",
        "name": "Mastercard",
        "description": "3D Secure Mastercard debit or credit card (East Africa & International)",
        "market_region": "both",
        "supported_currencies": ["UGX", "USD"],
        "supports_auto_renew": True,
        "requires_phone": False,
        "icon": "credit_card",
    },
    {
        "id": "pesapal",
        "provider": "pesapal",
        "method_type": "pesapal",
        "network": "PESAPAL",
        "name": "Pesapal (East Africa Mobile Money & Cards)",
        "description": "Pay via Pesapal API 3.0 hosted checkout (MTN, Airtel, M-Pesa, Visa & Mastercard)",
        "market_region": "uganda_east_africa",
        "supported_currencies": ["UGX", "USD"],
        "supports_auto_renew": False,
        "requires_phone": False,
        "icon": "account_balance_wallet",
    },
    {
        "id": "apple_pay",
        "provider": "flutterwave",
        "method_type": "apple_pay",
        "network": "APPLE_PAY",
        "name": "Apple Pay (International)",
        "description": "Fast international checkout with Apple Pay via Flutterwave",
        "market_region": "international",
        "supported_currencies": ["USD"],
        "supports_auto_renew": True,
        "requires_phone": False,
        "icon": "phone_iphone",
    },
    {
        "id": "google_pay",
        "provider": "flutterwave",
        "method_type": "google_pay",
        "network": "GOOGLE_PAY",
        "name": "Google Pay (International)",
        "description": "Fast international checkout with Google Pay via Flutterwave",
        "market_region": "international",
        "supported_currencies": ["USD"],
        "supports_auto_renew": True,
        "requires_phone": False,
        "icon": "wallet",
    },
    {
        "id": "international_card",
        "provider": "flutterwave",
        "method_type": "international_card",
        "network": "INTL_CARD",
        "name": "International Cards & Wallets (Amex / Discover / Global Visa)",
        "description": "Global multi-network card & wallet checkout in USD via Flutterwave",
        "market_region": "international",
        "supported_currencies": ["USD"],
        "supports_auto_renew": True,
        "requires_phone": False,
        "icon": "public",
    },
]


def to_decimal(value: Any, default: str = "0.00") -> Decimal:
    if value is None:
        return Decimal(default)
    if isinstance(value, Decimal):
        return value
    try:
        return Decimal(str(value))
    except Exception:
        return Decimal(default)


def round_currency(amount: Decimal, currency: str) -> Decimal:
    cur = currency.upper()
    info = SUPPORTED_CURRENCIES.get(cur, SUPPORTED_CURRENCIES["UGX"])
    quantum: Decimal = info["rounding_quantum"]
    return amount.quantize(quantum, rounding=ROUND_HALF_UP)


def format_currency(amount: Decimal, currency: str) -> str:
    cur = currency.upper()
    rounded = round_currency(amount, cur)
    if cur == "UGX":
        return f"UGX {int(rounded):,}"
    if cur == "USD":
        return f"${rounded:,.2f}"
    return f"{cur} {rounded:,.2f}"


def compute_calendar_renewal_date(
    start_dt: datetime,
    billing_period: str,
) -> datetime:
    """
    Computes calendar-aware renewal date:
    - daily: +1 day
    - weekly: +7 days
    - monthly: exact calendar month increment (clamping day to month's max days, e.g. Jan 31 -> Feb 28/29)
    - yearly: exact calendar year increment (clamping Feb 29 -> Feb 28 on non-leap year)
    """
    period = billing_period.lower().strip()
    if period == "daily":
        return start_dt + timedelta(days=1)
    if period == "weekly":
        return start_dt + timedelta(days=7)
    if period == "monthly":
        year = start_dt.year
        month = start_dt.month + 1
        if month > 12:
            month = 1
            year += 1
        max_day = calendar.monthrange(year, month)[1]
        day = min(start_dt.day, max_day)
        return start_dt.replace(year=year, month=month, day=day)
    if period == "yearly":
        year = start_dt.year + 1
        max_day = calendar.monthrange(year, start_dt.month)[1]
        day = min(start_dt.day, max_day)
        return start_dt.replace(year=year, day=day)
    return start_dt + timedelta(days=30)


def calculate_formula_price(
    daily_base_price: Decimal,
    period_days: int,
    discount_multiplier: Decimal,
    currency: str,
) -> Tuple[Decimal, Decimal, Decimal]:
    """
    Formula:
      Base (undiscounted) = D * period_days
      Final = D * period_days * discount_multiplier
      Savings = Base - Final
    Returns (undiscounted_price, final_price, savings_amount) rounded for the currency.
    """
    D = to_decimal(daily_base_price)
    days = Decimal(str(period_days))
    mult = to_decimal(discount_multiplier, "1.0000")

    undiscounted = round_currency(D * days, currency)
    final_price = round_currency(D * days * mult, currency)
    savings = max(Decimal("0"), undiscounted - final_price)
    return undiscounted, final_price, savings


async def load_billing_rules_config(db: AsyncSession) -> Dict[str, Any]:
    """
    Loads the singleton row from public.subscription_billing_rules (id = 1).
    """
    periods = {k: dict(v) for k, v in DEFAULT_BILLING_RULES.items()}
    meta: Dict[str, Any] = {
        "default_daily_price_ugx": Decimal("1000.00"),
        "base_currency": "UGX",
        "supported_currencies": ["UGX", "USD"],
        "usd_to_ugx_rate": Decimal("3700.0000"),
        "exchange_rate_provider": "manual_configured",
        "conversion_markup_pct": Decimal("0.00"),
        "ugx_rounding_unit": Decimal("1.00"),
        "usd_rounding_unit": Decimal("0.01"),
        "grace_period_days": 3,
        "price_protection_enabled": True,
        "proration_mode": "immediate_credit",
        "reminder_days_before": [7, 3, 1, 0],
    }
    try:
        res = await db.execute(
            text(
                """
                SELECT daily_multiplier, weekly_multiplier, monthly_multiplier, yearly_multiplier,
                       default_daily_price_ugx, base_currency, supported_currencies,
                       usd_to_ugx_rate, exchange_rate_provider, conversion_markup_pct,
                       ugx_rounding_unit, usd_rounding_unit, grace_period_days,
                       price_protection_enabled, proration_mode, reminder_days_before
                FROM public.subscription_billing_rules
                WHERE id = 1
                """
            )
        )
        row = res.first()
        if row:
            mult_map = {
                "daily": (1, to_decimal(row[0], "1.0000")),
                "weekly": (7, to_decimal(row[1], "0.9500")),
                "monthly": (30, to_decimal(row[2], "0.9300")),
                "yearly": (365, to_decimal(row[3], "0.9000")),
            }
            for p_key, (p_days, mult) in mult_map.items():
                disc_pct = (Decimal("1.0000") - mult) * Decimal("100")
                periods[p_key] = {
                    "billing_period": p_key,
                    "period_days": p_days,
                    "discount_multiplier": mult,
                    "discount_percent": disc_pct.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP),
                    "is_enabled": True,
                    "label": p_key.capitalize(),
                }
            meta["default_daily_price_ugx"] = to_decimal(row[4], "1000.00")
            meta["base_currency"] = str(row[5] or "UGX")
            meta["supported_currencies"] = row[6] if isinstance(row[6], list) else ["UGX", "USD"]
            meta["usd_to_ugx_rate"] = to_decimal(row[7], "3700.0000")
            meta["exchange_rate_provider"] = str(row[8] or "manual_configured")
            meta["conversion_markup_pct"] = to_decimal(row[9], "0.00")
            meta["ugx_rounding_unit"] = to_decimal(row[10], "1.00")
            meta["usd_rounding_unit"] = to_decimal(row[11], "0.01")
            meta["grace_period_days"] = int(row[12] if row[12] is not None else 3)
            meta["price_protection_enabled"] = bool(row[13]) if row[13] is not None else True
            meta["proration_mode"] = str(row[14] or "immediate_credit")
            meta["reminder_days_before"] = row[15] if isinstance(row[15], list) else [7, 3, 1, 0]
    except Exception:
        pass
    return {"periods": periods, "meta": meta}


async def load_billing_rules(db: AsyncSession) -> Dict[str, Dict[str, Any]]:
    cfg = await load_billing_rules_config(db)
    return cfg["periods"]


async def load_price_overrides(db: AsyncSession) -> Dict[Tuple[int, str, str], Dict[str, Any]]:
    """
    Returns active explicit price overrides keyed by (tier_id, billing_period, currency).
    """
    overrides: Dict[Tuple[int, str, str], Dict[str, Any]] = {}
    try:
        res = await db.execute(
            text(
                """
                SELECT tier_id, billing_period, currency, override_price,
                       promotional_price, promo_starts_at, promo_ends_at, is_enabled
                FROM public.subscription_prices
                WHERE effective_from <= NOW()
                """
            )
        )
        now = datetime.now(timezone.utc)
        for row in res.fetchall():
            t_id = int(row[0])
            b_period = str(row[1]).lower()
            cur = str(row[2]).upper()
            override_p = to_decimal(row[3]) if row[3] is not None else None
            promo_p = to_decimal(row[4]) if row[4] is not None else None
            p_start = row[5]
            p_end = row[6]
            is_enabled = bool(row[7]) if row[7] is not None else True

            active_promo = None
            if promo_p is not None:
                if (p_start is None or p_start <= now) and (p_end is None or p_end > now):
                    active_promo = promo_p

            overrides[(t_id, b_period, cur)] = {
                "override_price": override_p,
                "promotional_price": active_promo,
                "is_enabled": is_enabled,
            }
    except Exception:
        pass
    return overrides


def get_supported_payment_methods(currency: str) -> List[Dict[str, Any]]:
    cur = currency.upper()
    methods = []
    for m in PAYMENT_METHOD_MATRIX:
        item = dict(m)
        item["is_available_for_currency"] = cur in m["supported_currencies"]
        methods.append(item)
    return methods


async def get_all_plans_with_pricing(
    db: AsyncSession,
    display_currency: str = "UGX",
    include_inactive: bool = False,
) -> Dict[str, Any]:
    """
    Loads SILVER, GOLD, DIAMOND (and any additional admin-configured plans) from
    public.subscription_tiers and computes exact Daily, Weekly, Monthly, and Yearly
    prices in both UGX and USD using Decimal arithmetic.
    """
    cur = display_currency.upper() if display_currency else "UGX"
    if cur not in SUPPORTED_CURRENCIES:
        cur = "UGX"

    rules_cfg = await load_billing_rules_config(db)
    billing_rules = rules_cfg["periods"]
    rules_meta = rules_cfg["meta"]
    overrides = await load_price_overrides(db)

    where_clause = "WHERE COALESCE(is_archived, FALSE) = FALSE" if include_inactive else "WHERE is_active = TRUE AND COALESCE(is_archived, FALSE) = FALSE"
    res = await db.execute(
        text(
            f"""
            SELECT id, COALESCE(code, UPPER(name)) AS code, name, description,
                   COALESCE(daily_base_price_ugx, 1000.00) AS daily_base_price_ugx,
                   COALESCE(daily_base_price_usd, 0.30) AS daily_base_price_usd,
                   COALESCE(max_screens, 1) AS max_screens,
                   COALESCE(max_quality, '720p') AS max_quality,
                   COALESCE(supported_periods, '["daily","weekly","monthly","yearly"]'::jsonb) AS supported_periods,
                   COALESCE(entitlements, '{{}}'::jsonb) AS entitlements,
                   COALESCE(features, '[]'::jsonb) AS features,
                   COALESCE(is_active, TRUE) AS is_active,
                   COALESCE(sort_order, 10) AS sort_order
            FROM public.subscription_tiers
            {where_clause}
            ORDER BY sort_order ASC, id ASC
            """
        )
    )
    rows = res.fetchall()

    plans: List[Dict[str, Any]] = []
    for row in rows:
        tier_id = int(row[0])
        code = str(row[1]).upper()
        daily_ugx = to_decimal(row[4], "1000.00")
        daily_usd = to_decimal(row[5], "0.30")

        raw_periods = row[8]
        if isinstance(raw_periods, str):
            try:
                raw_periods = json.loads(raw_periods)
            except Exception:
                raw_periods = ["daily", "weekly", "monthly", "yearly"]
        allowed_periods: List[str] = (
            [str(x).lower() for x in raw_periods]
            if isinstance(raw_periods, list)
            else ["daily", "weekly", "monthly", "yearly"]
        )

        raw_ent = row[9]
        if isinstance(raw_ent, str):
            try:
                raw_ent = json.loads(raw_ent)
            except Exception:
                raw_ent = {}
        entitlements = raw_ent if isinstance(raw_ent, dict) else {}

        raw_feat = row[10]
        if isinstance(raw_feat, str):
            try:
                raw_feat = json.loads(raw_feat)
            except Exception:
                raw_feat = []
        features = raw_feat if isinstance(raw_feat, list) else []

        is_free_tier = (code == "FREE") or (daily_ugx == Decimal("0") and daily_usd == Decimal("0") and not entitlements.get("can_watch_premium_movies", False))
        default_reg_devices = 1 if is_free_tier else (2 if code == "SILVER" else (4 if code == "GOLD" else (10 if code == "FAMILY" else 8)))
        default_profiles = 1 if (is_free_tier or code == "SILVER") else (3 if code == "GOLD" else (6 if code == "FAMILY" else 5))
        default_downloads = 0 if (is_free_tier or code == "SILVER") else (20 if code == "GOLD" else (60 if code == "FAMILY" else 100))
        default_dl_quality = "none" if (is_free_tier or code == "SILVER") else ("720p" if code == "GOLD" else ("1080p" if code == "FAMILY" else "4K"))
        default_support = "standard" if (is_free_tier or code == "SILVER") else ("priority" if code == "GOLD" else "vip")

        # Authoritative JSONB entitlements decoupled from package name; fallbacks apply only when a key is omitted.
        merged_entitlements = {
            "can_watch_limited_catalog": bool(entitlements.get("can_watch_limited_catalog", True)),
            "can_watch_standard_movies": bool(entitlements.get("can_watch_standard_movies", not is_free_tier)),
            "can_watch_premium_movies": bool(entitlements.get("can_watch_premium_movies", code in ("GOLD", "DIAMOND", "FAMILY"))),
            "can_watch_standard_series": bool(entitlements.get("can_watch_standard_series", not is_free_tier)),
            "can_watch_premium_series": bool(entitlements.get("can_watch_premium_series", code in ("GOLD", "DIAMOND", "FAMILY"))),
            "can_watch_live_sports": bool(entitlements.get("can_watch_live_sports", not is_free_tier)),
            "can_watch_premium_sports": bool(entitlements.get("can_watch_premium_sports", code in ("DIAMOND", "FAMILY"))),
            "can_download": bool(entitlements.get("can_download", code in ("GOLD", "DIAMOND", "FAMILY"))),
            "can_use_advanced_ai": bool(entitlements.get("can_use_advanced_ai", code in ("GOLD", "DIAMOND", "FAMILY"))),
            "can_use_movie_dna": bool(entitlements.get("can_use_movie_dna", code in ("GOLD", "DIAMOND", "FAMILY"))),
            "can_access_early_releases": bool(entitlements.get("can_access_early_releases", code in ("DIAMOND", "FAMILY"))),
            "can_manage_household_profiles": bool(entitlements.get("can_manage_household_profiles", default_profiles > 1)),
            "ads_enabled": bool(entitlements.get("ads_enabled", is_free_tier or code == "SILVER")),
            "support_priority": str(entitlements.get("support_priority", default_support)),
            "max_stream_quality": str(entitlements.get("max_stream_quality", row[7] or ("480p" if is_free_tier else "720p"))),
            "max_concurrent_streams": int(entitlements.get("max_concurrent_streams", row[6] or (5 if code == "FAMILY" else 1))),
            "max_registered_devices": int(entitlements.get("max_registered_devices", default_reg_devices)),
            "max_profiles": int(entitlements.get("max_profiles", default_profiles)),
            "max_active_downloads": int(entitlements.get("max_active_downloads", default_downloads)),
            "max_download_quality": str(entitlements.get("max_download_quality", default_dl_quality)),
        }

        pricing_by_currency: Dict[str, Dict[str, Any]] = {}
        for currency_code in ("UGX", "USD"):
            daily_base = daily_ugx if currency_code == "UGX" else daily_usd
            period_quote_map: Dict[str, Any] = {}
            for period_key in ("daily", "weekly", "monthly", "yearly"):
                rule = billing_rules.get(period_key, DEFAULT_BILLING_RULES[period_key])
                ovr = overrides.get((tier_id, period_key, currency_code), {})
                ovr_enabled = ovr.get("is_enabled", True)
                period_enabled = bool(rule["is_enabled"]) and (period_key in allowed_periods) and ovr_enabled

                undiscounted, calculated_price, savings = calculate_formula_price(
                    daily_base_price=daily_base,
                    period_days=int(rule["period_days"]),
                    discount_multiplier=to_decimal(rule["discount_multiplier"], "1.0000"),
                    currency=currency_code,
                )
                override_val = ovr.get("override_price")
                promo_val = ovr.get("promotional_price")

                if promo_val is not None:
                    final_amount = round_currency(promo_val, currency_code)
                elif override_val is not None:
                    final_amount = round_currency(override_val, currency_code)
                else:
                    final_amount = calculated_price

                effective_savings = max(Decimal("0"), undiscounted - final_amount)

                period_quote_map[period_key] = {
                    "billing_period": period_key,
                    "label": rule["label"],
                    "period_days": int(rule["period_days"]),
                    "is_enabled": period_enabled,
                    "daily_base_price": str(round_currency(daily_base, currency_code)),
                    "discount_multiplier": str(rule["discount_multiplier"]),
                    "discount_percent": float(rule["discount_percent"]),
                    "undiscounted_amount": str(undiscounted),
                    "calculated_amount": str(calculated_price),
                    "amount": str(final_amount),
                    "amount_numeric": float(final_amount),
                    "savings_amount": str(effective_savings),
                    "formatted_amount": format_currency(final_amount, currency_code),
                    "formatted_undiscounted": format_currency(undiscounted, currency_code),
                    "formatted_savings": format_currency(effective_savings, currency_code),
                    "is_overridden": override_val is not None,
                    "is_promotional": promo_val is not None,
                    "currency": currency_code,
                }
            pricing_by_currency[currency_code] = period_quote_map

        selected_pricing: Dict[str, Any] = pricing_by_currency.get(cur) or pricing_by_currency["UGX"]
        monthly_quote: Dict[str, Any] = selected_pricing.get("monthly") or selected_pricing.get("daily") or {}

        plans.append(
            {
                "id": str(tier_id),
                "tier_id": tier_id,
                "code": code,
                "name": str(row[2]),
                "description": str(row[3] or ""),
                "daily_base_price_ugx": str(round_currency(daily_ugx, "UGX")),
                "daily_base_price_usd": str(round_currency(daily_usd, "USD")),
                "display_currency": cur,
                "price": float(monthly_quote.get("amount", 0)),
                "currency": cur,
                "duration_days": 30,
                "discount_percent": float(monthly_quote.get("discount_percent", 0)),
                "max_screens": merged_entitlements["max_concurrent_streams"],
                "max_quality": merged_entitlements["max_stream_quality"],
                "max_registered_devices": merged_entitlements["max_registered_devices"],
                "max_profiles": merged_entitlements["max_profiles"],
                "max_active_downloads": merged_entitlements["max_active_downloads"],
                "max_download_quality": merged_entitlements["max_download_quality"],
                "ads_enabled": merged_entitlements["ads_enabled"],
                "support_priority": merged_entitlements["support_priority"],
                "allowed_billing_periods": allowed_periods,
                "entitlements": merged_entitlements,
                "features": features,
                "pricing": selected_pricing,
                "pricing_by_currency": pricing_by_currency,
                "is_active": bool(row[11]),
                "sort_order": int(row[12]),
            }
        )

    return {
        "display_currency": cur,
        "supported_currencies": list(SUPPORTED_CURRENCIES.values()),
        "billing_rules": {
            k: {
                "billing_period": v["billing_period"],
                "period_days": v["period_days"],
                "discount_multiplier": str(v["discount_multiplier"]),
                "discount_percent": float(v["discount_percent"]),
                "is_enabled": v["is_enabled"],
                "label": v["label"],
            }
            for k, v in billing_rules.items()
        },
        "billing_config": {
            "default_daily_price_ugx": str(rules_meta["default_daily_price_ugx"]),
            "base_currency": rules_meta["base_currency"],
            "usd_to_ugx_rate": str(rules_meta["usd_to_ugx_rate"]),
            "grace_period_days": rules_meta["grace_period_days"],
            "price_protection_enabled": rules_meta["price_protection_enabled"],
            "proration_mode": rules_meta["proration_mode"],
            "reminder_days_before": rules_meta["reminder_days_before"],
        },
        "payment_methods": get_supported_payment_methods(cur),
        "plans": plans,
    }


async def validate_and_apply_promotion(
    db: AsyncSession,
    promo_code: Optional[str],
    tier_code: str,
    billing_period: str,
    currency: str,
    subtotal_amount: Decimal,
    user_id: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Validates a promotion/coupon code against public.promotions and returns exact Decimal discount.
    """
    if promo_code is None:
        return {
            "applied": False,
            "code": None,
            "promotion_id": None,
            "discount_amount": Decimal("0"),
            "final_amount": subtotal_amount,
            "free_trial_days": 0,
            "message": None,
        }
    clean_code = str(promo_code).strip().upper()
    if not clean_code:
        return {
            "applied": False,
            "code": None,
            "promotion_id": None,
            "discount_amount": Decimal("0"),
            "final_amount": subtotal_amount,
            "free_trial_days": 0,
            "message": None,
        }
    res = await db.execute(
        text(
            """
            SELECT id, code, name, discount_type, discount_value, currency,
                   COALESCE(trial_days, 0) AS trial_days,
                   applicable_plans, applicable_periods,
                   max_redemptions, current_redemptions, max_per_user,
                   first_time_only, starts_at, expires_at, is_active
            FROM public.promotions
            WHERE UPPER(code) = :code
            LIMIT 1
            """
        ),
        {"code": clean_code},
    )
    row = res.first()
    if not row:
        raise ValueError(f"Invalid promotion code '{clean_code}'")

    (
        promo_id,
        code,
        name,
        discount_type,
        discount_value,
        promo_currency,
        trial_days,
        applicable_plans,
        applicable_periods,
        max_redemptions,
        current_redemptions,
        max_per_user,
        first_time_only,
        starts_at,
        expires_at,
        is_active,
    ) = row

    now = datetime.now(timezone.utc)
    if not is_active:
        raise ValueError(f"Promotion code '{clean_code}' is no longer active")
    if starts_at and starts_at > now:
        raise ValueError(f"Promotion code '{clean_code}' is not yet active")
    if expires_at and expires_at < now:
        raise ValueError(f"Promotion code '{clean_code}' has expired")
    if max_redemptions is not None and int(current_redemptions or 0) >= int(max_redemptions):
        raise ValueError(f"Promotion code '{clean_code}' has reached its maximum redemption limit")

    plans_list = applicable_plans if isinstance(applicable_plans, list) else []
    if plans_list and tier_code.upper() not in [str(p).upper() for p in plans_list]:
        raise ValueError(f"Promotion code '{clean_code}' is not eligible for the {tier_code} plan")

    periods_list = applicable_periods if isinstance(applicable_periods, list) else []
    if periods_list and billing_period.lower() not in [str(p).lower() for p in periods_list]:
        raise ValueError(f"Promotion code '{clean_code}' is not eligible for {billing_period} billing")

    if user_id:
        user_redemptions_res = await db.execute(
            text(
                """
                SELECT COUNT(*) FROM public.promotion_redemptions
                WHERE promotion_id = :pid AND user_id::text = :uid
                """
            ),
            {"pid": promo_id, "uid": str(user_id)},
        )
        user_count = int(user_redemptions_res.scalar() or 0)
        if max_per_user is not None and user_count >= int(max_per_user):
            raise ValueError(f"You have already used promotion code '{clean_code}'")

        if first_time_only:
            prev_sub_res = await db.execute(
                text(
                    """
                    SELECT COUNT(*) FROM public.user_subscriptions
                    WHERE user_id::text = :uid AND status IN ('active', 'expired', 'cancelled', 'cancelled_at_period_end')
                    """
                ),
                {"uid": str(user_id)},
            )
            if int(prev_sub_res.scalar() or 0) > 0:
                raise ValueError(f"Promotion code '{clean_code}' is reserved for first-time subscribers")

    disc_val = to_decimal(discount_value, "0")
    discount_amount = Decimal("0")
    free_trial_days = int(trial_days or 0)

    if discount_type == "percentage":
        pct = min(Decimal("100"), max(Decimal("0"), disc_val))
        discount_amount = round_currency(subtotal_amount * (pct / Decimal("100")), currency)
    elif discount_type == "fixed_amount":
        if promo_currency and str(promo_currency).upper() != currency.upper():
            raise ValueError(f"Promotion code '{clean_code}' is only valid for {promo_currency} checkout")
        discount_amount = min(subtotal_amount, round_currency(disc_val, currency))
    elif discount_type in ("free_trial", "free_trial_days"):
        if free_trial_days <= 0:
            free_trial_days = max(1, int(disc_val))

    final_amount = max(Decimal("0"), subtotal_amount - discount_amount)
    return {
        "applied": True,
        "code": clean_code,
        "name": name,
        "promotion_id": str(promo_id),
        "discount_type": discount_type,
        "discount_value": str(disc_val),
        "discount_amount": discount_amount,
        "final_amount": final_amount,
        "free_trial_days": free_trial_days,
        "message": f"Promo '{clean_code}' applied ({name})",
    }


async def compute_checkout_quote(
    db: AsyncSession,
    tier_identifier: str,
    billing_period: str = "monthly",
    currency: str = "UGX",
    promo_code: Optional[str] = None,
    user_id: Optional[str] = None,
    proration_credit: Decimal = Decimal("0"),
) -> Dict[str, Any]:
    """
    Computes an authoritative server-side checkout quote using Decimal arithmetic.
    """
    cur = currency.upper().strip() if currency else "UGX"
    if cur not in SUPPORTED_CURRENCIES:
        raise ValueError(f"Unsupported currency '{cur}'. Supported: UGX, USD")

    period = billing_period.lower().strip() if billing_period else "monthly"
    if period not in DEFAULT_BILLING_RULES:
        raise ValueError(f"Invalid billing period '{period}'. Must be daily, weekly, monthly, or yearly.")

    catalog = await get_all_plans_with_pricing(db, display_currency=cur, include_inactive=False)
    matched_plan: Dict[str, Any] = {}
    ident = str(tier_identifier).strip()
    for p in catalog["plans"]:
        if (
            str(p["tier_id"]) == ident
            or str(p["code"]).upper() == ident.upper()
            or str(p["name"]).upper() == ident.upper()
        ):
            matched_plan = p
            break

    # Fallback mapping for legacy IDs tier-1 / tier-2
    if not matched_plan and catalog["plans"]:
        if ident == "tier-1":
            matched_plan = catalog["plans"][0]
            period = "daily"
        elif ident == "tier-2":
            matched_plan = catalog["plans"][0]
            period = "monthly"

    if not matched_plan:
        raise ValueError(f"Subscription plan '{tier_identifier}' not found or inactive")

    period_quote: Dict[str, Any] = matched_plan["pricing_by_currency"][cur].get(period) or {}
    if not period_quote or not period_quote.get("is_enabled"):
        raise ValueError(f"Billing period '{period}' is not enabled for {matched_plan['name']}")

    subtotal = to_decimal(period_quote["amount"])
    undiscounted = to_decimal(period_quote["undiscounted_amount"])
    period_savings = to_decimal(period_quote["savings_amount"])

    promo_result = await validate_and_apply_promotion(
        db=db,
        promo_code=promo_code,
        tier_code=matched_plan["code"],
        billing_period=period,
        currency=cur,
        subtotal_amount=subtotal,
        user_id=user_id,
    )

    promo_discount = promo_result["discount_amount"]
    after_promo = promo_result["final_amount"]
    applied_credit = min(after_promo, round_currency(max(Decimal("0"), proration_credit), cur))
    total_due = max(Decimal("0"), after_promo - applied_credit)

    now = datetime.now(timezone.utc)
    next_renewal = compute_calendar_renewal_date(now, period)
    if promo_result["free_trial_days"] > 0:
        next_renewal = next_renewal + timedelta(days=int(promo_result["free_trial_days"]))

    return {
        "tier_id": matched_plan["tier_id"],
        "plan_code": matched_plan["code"],
        "plan_name": matched_plan["name"],
        "billing_period": period,
        "period_days": int(period_quote["period_days"]),
        "currency": cur,
        "daily_base_price": period_quote["daily_base_price"],
        "discount_multiplier": period_quote["discount_multiplier"],
        "period_discount_percent": period_quote["discount_percent"],
        "undiscounted_amount": str(undiscounted),
        "subtotal_amount": str(subtotal),
        "period_savings_amount": str(period_savings),
        "promo_applied": promo_result["applied"],
        "promo_code": promo_result["code"],
        "promotion_id": promo_result["promotion_id"],
        "free_trial_days": int(promo_result["free_trial_days"]),
        "promo_discount_amount": str(promo_discount),
        "proration_credit_amount": str(applied_credit),
        "tax_amount": "0",
        "total_amount": str(total_due),
        "total_amount_numeric": float(total_due),
        "formatted_subtotal": format_currency(subtotal, cur),
        "formatted_promo_discount": format_currency(promo_discount, cur),
        "formatted_proration_credit": format_currency(applied_credit, cur),
        "formatted_total": format_currency(total_due, cur),
        "renewal_amount": str(subtotal),
        "formatted_renewal_amount": format_currency(subtotal, cur),
        "starts_at": now.isoformat(),
        "renews_at": next_renewal.isoformat(),
        "entitlements": matched_plan["entitlements"],
        "supported_payment_methods": [
            m for m in get_supported_payment_methods(cur) if m["is_available_for_currency"]
        ],
    }
