from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import text
from app.core.database import get_db
from app.core.security import get_current_user, RoleChecker
from datetime import datetime, timedelta, timezone
from typing import List, Optional
import httpx
import uuid
import json
from app.core.config import settings
from app.services.ai_service import AIService

router = APIRouter()

# ── Flutterwave Configuration ───────────────────────────────────────────────

FLW_BASE_URL = "https://api.flutterwave.com/v3"

def _flw_headers() -> dict:
    key = settings.FLW_SECRET_KEY.strip()
    if not key or key == "mock":
        return {}
    return {
        "Authorization": f"Bearer {key}",
        "Content-Type": "application/json"
    }

# ── Endpoints ────────────────────────────────────────────────────────────────

@router.get("/tiers", response_model=List[dict])
async def get_pricing_tiers(db: AsyncSession = Depends(get_db)):
    """Retrieves all active billing plans configured in CMS"""
    query = await db.execute(text("SELECT id, name, description, duration_days, price, currency, discount_percent FROM subscription_tiers WHERE is_active = true"))
    tiers = query.all()
    
    if not tiers:
        # Default mock fallback tiers
        return [
            {"id": "tier-1", "name": "Daily Pass", "description": "24-hour access", "duration_days": 1, "price": 5000.00, "currency": "UGX", "discount_percent": 0.0},
            {"id": "tier-2", "name": "Monthly Subscription", "description": "30-day access", "duration_days": 30, "price": 30000.00, "currency": "UGX", "discount_percent": 0.0}
        ]
        
    return [
        {
            "id": str(t[0]),
            "name": t[1],
            "description": t[2],
            "duration_days": t[3],
            "price": float(t[4]),
            "currency": t[5],
            "discount_percent": float(t[6])
        } for t in tiers
    ]


@router.post("/checkout")
async def create_checkout_session(
    tier_id: str, 
    coupon_code: Optional[str] = None,
    user: dict = Depends(get_current_user),
    db: AsyncSession = Depends(get_db)
):
    """Creates a real Flutterwave payment link or falls back to mock behavior"""
    user_id = user.get("sub")
    email = user.get("email", f"user_{user_id}@viesmfix.com")
    name = user.get("name", "ViesMFix Customer")
    
    # 1. Fetch Tier from DB
    duration_days = 30
    price_ugx = 30000.00
    tier_name = "Monthly Subscription"
    currency = "UGX"
    
    try:
        tier_query = await db.execute(
            text("SELECT duration_days, price, name, currency FROM subscription_tiers WHERE id::text = :tid"),
            {"tid": tier_id}
        )
        tier = tier_query.first()
        if tier:
            duration_days, price_ugx, tier_name, currency = tier
    except Exception:
        # Check standard default IDs if UUID check fails
        if tier_id == "tier-1":
            duration_days, price_ugx, tier_name = 1, 5000.00, "Daily Pass"
        elif tier_id == "tier-2":
            duration_days, price_ugx, tier_name = 30, 30000.00, "Monthly Subscription"
            
    # Apply local coupon discount if provided (mock logic for DB-stored coupons)
    if coupon_code:
        # Example validation - in production, check DB
        if coupon_code.upper() in ["SAVE10", "PROMO50"]:
            discount = 0.50 if coupon_code.upper() == "PROMO50" else 0.10
            price_ugx = price_ugx * (1 - discount)

    # 1.5 AI Fraud Analysis (Flagging Mode)
    # In production, query the DB for user's recent failed transactions and IPs
    mock_recent_tx = [] 
    mock_ip_history = ["192.168.1.1"]
    fraud_analysis = await AIService.detect_fraudulent_pattern(user_id, mock_recent_tx, mock_ip_history)
    is_high_risk = fraud_analysis.get("is_high_risk", False)
    
    # 2. Fallback to mock injection if flutterwave is not configured
    headers = _flw_headers()
    if not headers:
        starts = datetime.now(timezone.utc)
        ends = starts + timedelta(days=duration_days)
        try:
            await db.execute(
                text("INSERT INTO user_subscriptions (user_id, tier_id, status, starts_at, ends_at, payment_method, payment_ref) VALUES (:uid, :tid, 'active', :starts, :ends, 'flutterwave_mock', :ref)"),
                {"uid": user_id, "tid": None if tier_id.startswith("tier-") else tier_id, "starts": starts, "ends": ends, "ref": f"flw_mock_{starts.timestamp()}"}
            )
            await db.commit()
        except Exception:
            await db.rollback()
        return {"checkout_url": "mock_success", "message": "Mock checkout succeeded"}

    # 3. Create Real Flutterwave Payment Link
    tx_ref = f"tx-{uuid.uuid4().hex[:12]}"
    payload = {
        "tx_ref": tx_ref,
        "amount": price_ugx,
        "currency": currency,
        "redirect_url": "https://viesmfix.com/payment/success",
        "meta": {
            "user_id": user_id,
            "tier_id": tier_id,
            "duration_days": duration_days
        },
        "customer": {
            "email": email,
            "name": name
        },
        "customizations": {
            "title": "ViesMFix Subscription",
            "description": tier_name,
            "logo": "https://viesmfix.com/logo.png"
        }
    }

    try:
        async with httpx.AsyncClient() as client:
            resp = await client.post(f"{FLW_BASE_URL}/payments", json=payload, headers=headers)
            data = resp.json()
            if data.get("status") == "success":
                return {"checkout_url": data["data"]["link"]}
            else:
                raise HTTPException(status_code=400, detail=data.get("message", "Flutterwave error"))
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@router.post("/webhook/flutterwave")
async def flutterwave_webhook(request: Request, db: AsyncSession = Depends(get_db)):
    """Receives asynchronous Flutterwave webhook events to fulfill subscriptions securely"""
    
    # 1. Verify Secret Hash
    verif_hash = request.headers.get("verif-hash")
    if settings.FLW_SECRET_HASH != "mock" and verif_hash != settings.FLW_SECRET_HASH:
        raise HTTPException(status_code=401, detail="Invalid signature")

    payload = await request.json()
    
    # 2. Extract Event Data
    # Flutterwave sends event='charge.completed' for successful payments
    if payload.get("event") == "charge.completed" or payload.get("status") == "successful":
        tx_id = payload.get("data", {}).get("id")
        
        if not tx_id:
            return {"status": "ignored_no_tx_id"}

        headers = _flw_headers()
        if not headers:
            return {"status": "mock_mode_ignored"}

        # 3. Server-to-Server Verification (Crucial for Flutterwave)
        async with httpx.AsyncClient() as client:
            resp = await client.get(f"{FLW_BASE_URL}/transactions/{tx_id}/verify", headers=headers)
            verify_data = resp.json()
            
        if verify_data.get("status") == "success":
            v_data = verify_data["data"]
            if v_data.get("status") == "successful":
                
                # Payment is truly verified, extract metadata
                meta = v_data.get("meta", {})
                user_id = meta.get("user_id")
                tier_id = meta.get("tier_id")
                duration_days = int(meta.get("duration_days", 30))
                
                if user_id and tier_id:
                    starts = datetime.now(timezone.utc)
                    ends = starts + timedelta(days=duration_days)
                    try:
                        await db.execute(
                            text(
                                "INSERT INTO user_subscriptions (user_id, tier_id, status, starts_at, ends_at, payment_method, payment_ref) "
                                "VALUES (:uid, :tid, 'active', :starts, :ends, 'flutterwave', :ref)"
                            ),
                            {
                                "uid": user_id, 
                                "tid": None if tier_id.startswith("tier-") else tier_id, 
                                "starts": starts, 
                                "ends": ends, 
                                "ref": str(tx_id)
                            }
                        )
                        await db.commit()
                    except Exception as e:
                        await db.rollback()
                        print(f"[Webhook Error] Failed to inject subscription for {user_id}: {e}")

    return {"status": "success"}


# ── Phase 6: Subscriptions & Payments Extended ───────────────────────────────

@router.get("/subscriptions/me")
async def get_my_subscription(user: dict = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """Retrieves active billing configuration for the current user"""
    user_id = user.get("sub")
    try:
        query = await db.execute(
            text("SELECT status, starts_at, ends_at, tier_id, payment_ref FROM user_subscriptions WHERE user_id = :uid ORDER BY ends_at DESC LIMIT 1"),
            {"uid": user_id}
        )
        sub = query.first()
        if not sub:
            return {"status": "inactive"}
            
        status, starts_at, ends_at, tier_id, payment_ref = sub
        return {
            "status": status,
            "starts_at": starts_at.isoformat() if starts_at else None,
            "ends_at": ends_at.isoformat() if ends_at else None,
            "tier_id": str(tier_id) if tier_id else None,
            "provider_reference": payment_ref,
            "is_active": status == "active" and (not ends_at or ends_at > datetime.now(timezone.utc))
        }
    except Exception as e:
        return {"status": "error", "detail": str(e)}


@router.post("/subscriptions/cancel")
async def cancel_my_subscription(user: dict = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """Instructs the system to cancel auto-renewal at period end"""
    user_id = user.get("sub")
    try:
        query = await db.execute(
            text("SELECT id, payment_ref FROM user_subscriptions WHERE user_id = :uid AND status = 'active' LIMIT 1"),
            {"uid": user_id}
        )
        sub = query.first()
        if not sub:
            raise HTTPException(status_code=400, detail="No active subscription found")
            
        sub_id, payment_ref = sub
        
        # In Flutterwave, if you created a recurring payment plan, you'd cancel it here via API.
        # Assuming simple one-off payments right now, we just update local state.
            
        # Update local postgres flag
        await db.execute(
            text("UPDATE user_subscriptions SET status = 'cancelled_at_period_end' WHERE id = :id"),
            {"id": sub_id}
        )
        await db.commit()
        return {"success": True, "message": "Subscription will not auto-renew."}
    except Exception as e:
        await db.rollback()
        raise HTTPException(status_code=500, detail=str(e))


@router.get("/billing/invoices")
async def list_my_invoices(user: dict = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """Retrieves PDF invoice history for the user's dashboard"""
    # Mocking standard invoice history for local development without connecting to a real Invoice API
    mock_invoices = [
        {"id": "inv_12345", "amount_due": 30000, "currency": "UGX", "status": "paid", "pdf_url": "https://viesmfix.com/mock-invoice-12345.pdf", "created": int((datetime.now() - timedelta(days=30)).timestamp())},
        {"id": "inv_12346", "amount_due": 30000, "currency": "UGX", "status": "paid", "pdf_url": "https://viesmfix.com/mock-invoice-12346.pdf", "created": int(datetime.now().timestamp())}
    ]
    return {"invoices": mock_invoices, "mock_fallback": True}


@router.get("/coupon/validate")
async def validate_coupon(code: str):
    """Validates coupon discount codes locally"""
    code_upper = code.upper()
    if code_upper in ["SAVE10", "VIEMSFREE", "PROMO50"]:
        discount = 50.00 if code_upper == "PROMO50" else 10.00
        if code_upper == "VIEMSFREE":
            discount = 100.00
        return {"valid": True, "discount_percent": discount, "code": code_upper}
    raise HTTPException(status_code=400, detail="Invalid or expired coupon code")


@router.get("/feature-flag/global-bypass")
async def check_global_bypass_status(db: AsyncSession = Depends(get_db)):
    """Queries feature toggles status for global bypass check"""
    try:
        res = await db.execute(text("SELECT value FROM feature_flags WHERE key = 'subscriptions_enabled'"))
        val = res.first()
        if val:
            return {"subscriptions_enabled": val[0]}
    except Exception:
        pass
    return {"global_bypass": False}


@router.post("/feature-flag/global-bypass", dependencies=[Depends(RoleChecker(["super_admin"]))])
async def toggle_global_bypass(enable: bool, db: AsyncSession = Depends(get_db)):
    """Admins can activate the global subscription kill-switch during outages or promotions"""
    try:
        await db.execute(
            text("UPDATE feature_flags SET value = :val WHERE key = 'subscriptions_enabled'"),
            {"val": "true" if enable else "false"}
        )
        await db.commit()
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Database update failed: {str(e)}")
    return {"success": True, "global_bypass_active": enable}
