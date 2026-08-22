import httpx
from typing import Optional
from app.core.config import settings

class CloudflareService:
    @staticmethod
    async def get_r2_signed_url(key: str, method: str = "GET", expires_in: int = 3600) -> str:
        """Generates a signed URL for reading/writing media files to R2 bucket"""
        if settings.CLOUDFLARE_R2_ACCESS_KEY == "mock":
            # Return a simple mock url fallback for local testing
            return f"https://mock-r2-cdn.viesmfix.local/{settings.CLOUDFLARE_R2_BUCKET}/{key}?signed=true"
            
        # Standard S3 signed URL mechanism using boto3
        import boto3
        from botocore.config import Config
        try:
            s3_client = boto3.client(
                's3',
                endpoint_url=f"https://{settings.CLOUDFLARE_ACCOUNT_ID}.r2.cloudflarestorage.com",
                aws_access_key_id=settings.CLOUDFLARE_R2_ACCESS_KEY,
                aws_secret_access_key=settings.CLOUDFLARE_R2_SECRET_KEY,
                config=Config(signature_version='s3v4')
            )
            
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
            return f"mock_signed_token_for_{video_id}"
            
        url = f"https://api.cloudflare.com/client/v4/accounts/{settings.CLOUDFLARE_ACCOUNT_ID}/stream/{video_id}/token"
        headers = {
            "Authorization": f"Bearer {settings.CLOUDFLARE_STREAM_TOKEN}",
            "Content-Type": "application/json"
        }
        
        try:
            async with httpx.AsyncClient() as client:
                resp = await client.post(url, headers=headers, timeout=5.0)
                if resp.status_code == 200:
                    data = resp.json()
                    return data.get("result", {}).get("token", "")
        except Exception:
            pass
        return f"failed_signed_token_for_{video_id}"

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
