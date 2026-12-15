import httpx
from typing import Any, Optional
from app.core.config import settings

class CloudflareService:
    @staticmethod
    def _stream_headers() -> dict[str, str]:
        token = settings.CLOUDFLARE_STREAM_TOKEN.strip()
        if not token or token == "mock":
            raise RuntimeError("Cloudflare Stream is not configured")
        return {
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        }

    @staticmethod
    def _stream_url(path: str) -> str:
        account_id = settings.CLOUDFLARE_ACCOUNT_ID.strip()
        if not account_id or account_id == "mock":
            raise RuntimeError("Cloudflare account is not configured")
        return f"https://api.cloudflare.com/client/v4/accounts/{account_id}/stream/{path.lstrip('/')}"

    @staticmethod
    async def create_direct_upload(
        *,
        movie_id: int,
        upload_session_id: str,
        max_duration_seconds: int = 86_400,
    ) -> dict[str, Any]:
        """Create a one-time Cloudflare Stream direct-upload URL.

        The upload URL is safe to return to the browser; the API token is not.
        """
        payload = {
            "maxDurationSeconds": max_duration_seconds,
            "meta": {
                "movie_id": str(movie_id),
                "upload_session_id": upload_session_id,
            },
        }
        async with httpx.AsyncClient(timeout=15.0) as client:
            response = await client.post(
                CloudflareService._stream_url("direct_upload"),
                headers=CloudflareService._stream_headers(),
                json=payload,
            )
            response.raise_for_status()
            data = response.json()

        if not data.get("success"):
            raise RuntimeError(data.get("errors") or "Cloudflare rejected direct upload")
        result = data.get("result") or {}
        upload_url = result.get("uploadURL") or result.get("uploadUrl")
        if not upload_url:
            raise RuntimeError("Cloudflare did not return an upload URL")
        return {
            "uid": result.get("uid"),
            "upload_url": upload_url,
            "expires_at": result.get("expiry"),
        }

    @staticmethod
    async def get_stream_video(video_id: str) -> dict[str, Any]:
        """Read authoritative processing state from Cloudflare Stream."""
        async with httpx.AsyncClient(timeout=10.0) as client:
            response = await client.get(
                CloudflareService._stream_url(video_id),
                headers=CloudflareService._stream_headers(),
            )
            response.raise_for_status()
            data = response.json()
        if not data.get("success"):
            raise RuntimeError(data.get("errors") or "Cloudflare video lookup failed")
        return data.get("result") or {}

    _r2_client = None

    @classmethod
    def _get_r2_client(cls):
        if cls._r2_client is None:
            import boto3
            from botocore.config import Config
            cls._r2_client = boto3.client(
                's3',
                endpoint_url=f"https://{settings.CLOUDFLARE_ACCOUNT_ID}.r2.cloudflarestorage.com",
                aws_access_key_id=settings.CLOUDFLARE_R2_ACCESS_KEY,
                aws_secret_access_key=settings.CLOUDFLARE_R2_SECRET_KEY,
                config=Config(signature_version='s3v4')
            )
        return cls._r2_client

    @staticmethod
    async def get_r2_signed_url(key: str, method: str = "GET", expires_in: int = 3600) -> str:
        """Generates a signed URL for reading/writing media files to R2 bucket"""
        if settings.CLOUDFLARE_R2_ACCESS_KEY == "mock":
            # Return a simple mock url fallback for local testing
            return f"https://mock-r2-cdn.viesmfix.local/{settings.CLOUDFLARE_R2_BUCKET}/{key}?signed=true"
            
        # Standard S3 signed URL mechanism using cached boto3 client
        try:
            s3_client = CloudflareService._get_r2_client()
            
            client_method = "get_object" if method.upper() == "GET" else "put_object"
            params = {'Bucket': settings.CLOUDFLARE_R2_BUCKET, 'Key': key}
            
            signed_url = s3_client.generate_presigned_url(
                client_method,
                Params=params,
                ExpiresIn=expires_in
            )
            return signed_url
        except Exception:
            return f"https://fallback-cdn.viesmfix.com/r2-file/{key}"

    @staticmethod
    async def generate_stream_signed_token(video_id: str) -> str:
        """Obtains a secure signed token from Cloudflare Stream to prevent unauthorized video scraping"""
        if settings.CLOUDFLARE_STREAM_TOKEN == "mock":
            raise RuntimeError("Cloudflare Stream is not configured")
            
        url = f"https://api.cloudflare.com/client/v4/accounts/{settings.CLOUDFLARE_ACCOUNT_ID}/stream/{video_id}/token"
        headers = CloudflareService._stream_headers()
        
        try:
            async with httpx.AsyncClient() as client:
                resp = await client.post(url, headers=headers, timeout=5.0)
                if resp.status_code == 200:
                    data = resp.json()
                    token = data.get("result", {}).get("token")
                    if token:
                        return token
        except httpx.HTTPError as error:
            raise RuntimeError(f"Cloudflare playback token request failed: {error}") from error
        raise RuntimeError("Cloudflare did not return a playback token")

    @staticmethod
    async def verify_turnstile(token: str, ip_address: Optional[str] = None) -> bool:
        """Validates Cloudflare Turnstile CAPTCHA response token"""
        if settings.CLOUDFLARE_TURNSTILE_SECRET == "mock":
            return True
            
        validation_url = "https://challenges.cloudflare.com/turnstile/v0/siteverify"
        data = {
            "secret": settings.CLOUDFLARE_TURNSTILE_SECRET,
            "response": token
        }
        if ip_address:
            data["remoteip"] = ip_address
            
        try:
            async with httpx.AsyncClient() as client:
                resp = await client.post(validation_url, data=data, timeout=5.0)
                if resp.status_code == 200:
                    res = resp.json()
                    return res.get("success", False)
        except Exception:
            pass
        return False

    @staticmethod
    def get_optimized_image_url(image_id: str, variant: str = "public") -> str:
        """Formats the Cloudflare Images URL variant for posters and avatars"""
        if settings.CLOUDFLARE_ACCOUNT_ID == "mock":
            return f"https://images.viesmfix.local/mock_image_{image_id}.jpg"
        return f"https://imagedelivery.net/{settings.CLOUDFLARE_ACCOUNT_ID}/{image_id}/{variant}"

    @staticmethod
    async def copy_from_url(*, source_url: str, movie_id: int, title: str) -> dict[str, Any]:
        """Copies an external license-verified MP4 URL (e.g. Internet Archive) into Cloudflare Stream."""
        payload = {
            "url": source_url,
            "meta": {
                "name": title,
                "movie_id": str(movie_id),
            },
        }
        async with httpx.AsyncClient(timeout=20.0) as client:
            response = await client.post(
                CloudflareService._stream_url("copy"),
                headers=CloudflareService._stream_headers(),
                json=payload,
            )
            response.raise_for_status()
            data = response.json()
        if not data.get("success"):
            raise RuntimeError(data.get("errors") or "Cloudflare URL copy failed")
        result = data.get("result") or {}
        return {
            "uid": result.get("uid"),
            "status": (result.get("status") or {}).get("state", "queued"),
        }

