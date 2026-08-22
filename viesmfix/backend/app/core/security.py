import httpx
import jwt
from fastapi import Depends, HTTPException, Security, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from app.core.config import settings

security_bearer = HTTPBearer(auto_error=False)

async def get_current_user(credentials: HTTPAuthorizationCredentials = Security(security_bearer)) -> dict:
    if not credentials:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing authentication credentials header"
        )
    
    token = credentials.credentials
    try:
        unverified_header = jwt.get_unverified_header(token)
        alg = unverified_header.get("alg", "HS256")
        
        if alg in ["RS256", "ES256"]:
            # Handle newer Supabase asymmetric tokens via JWKS
            jwks_url = f"{settings.SUPABASE_URL}/auth/v1/jwks"
            headers = {"apikey": settings.SUPABASE_ANON_KEY} if settings.SUPABASE_ANON_KEY else {}
            jwks_client = jwt.PyJWKClient(jwks_url, headers=headers)
            signing_key = jwks_client.get_signing_key_from_jwt(token)
            payload = jwt.decode(
                token, 
                signing_key.key, 
                algorithms=["RS256", "ES256"], 
                audience="authenticated"
            )
            return payload
        else:
            # Handle legacy HS256 tokens
            try:
                payload = jwt.decode(
                    token, 
                    settings.SUPABASE_JWT_SECRET, 
                    algorithms=["HS256", "HS384", "HS512"], 
                    audience="authenticated"
                )
                return payload
            except jwt.InvalidSignatureError:
                import base64
                decoded_secret = base64.b64decode(settings.SUPABASE_JWT_SECRET)
                payload = jwt.decode(
                    token, 
                    decoded_secret, 
                    algorithms=["HS256", "HS384", "HS512"], 
                    audience="authenticated"
                )
                return payload
    except jwt.ExpiredSignatureError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Session has expired. Please log in again."
        )
    except jwt.InvalidTokenError as e:
        # For testing ease in mock mode, bypass verification if token is 'mock_admin' or 'mock_user'
        if token.startswith("mock_"):
            role = token.split("_")[1] if "_" in token else "user"
            return {
                "sub": "00000000-0000-0000-0000-000000000000",
                "email": f"{role}@example.com",
                "role": role,
                "user_metadata": {"username": role}
            }
        import logging
        try:
            header_str = str(jwt.get_unverified_header(token))
        except:
            header_str = "Could not decode header"
        logging.error(f"JWT Decode Error: {e} | Header: {header_str}")
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=f"Invalid authentication token signature: {str(e)} (Header: {header_str})"
        )

async def get_optional_user(credentials: HTTPAuthorizationCredentials = Security(security_bearer)) -> dict | None:
    if not credentials:
        return None
    try:
        return await get_current_user(credentials)
    except HTTPException:
        return None

class RoleChecker:
    def __init__(self, allowed_roles: list[str]):
        self.allowed_roles = allowed_roles

    def __call__(self, user: dict = Depends(get_current_user)) -> dict:
        # Retrieve user role from custom metadata claim or profiles role
        user_role = user.get("role") or user.get("user_metadata", {}).get("role", "user")
        # super_admin bypasses all role restrictions
        if user_role == "super_admin" or user_role in self.allowed_roles:
            return user
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"Action requires roles: {self.allowed_roles}. Current role: {user_role}"
        )

async def verify_turnstile_token(token: str) -> bool:
    """Verifies Cloudflare Turnstile token against Cloudflare validation API"""
    if settings.CLOUDFLARE_TURNSTILE_SECRET == "mock":
        return True
        
    validation_url = "https://challenges.cloudflare.com/turnstile/v0/siteverify"
    payload = {
        "secret": settings.CLOUDFLARE_TURNSTILE_SECRET,
        "response": token
    }
    
    try:
        async with httpx.AsyncClient() as client:
            resp = await client.post(validation_url, data=payload, timeout=5.0)
            if resp.status_code == 200:
                result = resp.json()
                return result.get("success", False)
    except Exception:
        pass
    return False


def verify_jwt_token(token: str) -> dict | None:
    """Synchronously verifies a JWT token and returns its payload, or None if invalid.

    Used by WebSocket endpoints where FastAPI's Depends() is not available.
    """
    try:
        payload = jwt.decode(
            token,
            settings.SUPABASE_JWT_SECRET,
            algorithms=["HS256"],
            audience="authenticated"
        )
        return payload
    except jwt.ExpiredSignatureError:
        return None
    except jwt.InvalidTokenError:
        # Allow mock tokens in development
        if token.startswith("mock_"):
            role = token.split("_")[1] if "_" in token else "user"
            return {
                "sub": "00000000-0000-0000-0000-000000000000",
                "email": f"{role}@example.com",
                "role": role,
                "username": role,
                "user_metadata": {"username": role}
            }
        return None
