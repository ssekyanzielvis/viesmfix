import base64
import hashlib
import hmac
import time

from app.core.config import settings
from app.routes.v1.streaming import _webhook_is_valid


def _signature(body: bytes, secret: str, timestamp: int, encoding: str) -> str:
    digest = hmac.new(
        secret.encode("utf-8"),
        f"{timestamp}.{body.decode('utf-8')}".encode("utf-8"),
        hashlib.sha256,
    ).digest()
    value = digest.hex() if encoding == "hex" else base64.b64encode(digest).decode("ascii")
    return f"time={timestamp},sig1={value}"


def test_cloudflare_webhook_accepts_hex_signature(monkeypatch):
    secret = "test-webhook-secret"
    body = b'{"uid":"video-1"}'
    timestamp = int(time.time())
    monkeypatch.setattr(settings, "CLOUDFLARE_STREAM_WEBHOOK_SECRET", secret)

    assert _webhook_is_valid(body, _signature(body, secret, timestamp, "hex"))


def test_cloudflare_webhook_accepts_base64_signature(monkeypatch):
    secret = "test-webhook-secret"
    body = b'{"uid":"video-1"}'
    timestamp = int(time.time())
    monkeypatch.setattr(settings, "CLOUDFLARE_STREAM_WEBHOOK_SECRET", secret)

    assert _webhook_is_valid(body, _signature(body, secret, timestamp, "base64"))


def test_cloudflare_webhook_rejects_stale_or_invalid_signature(monkeypatch):
    secret = "test-webhook-secret"
    body = b'{"uid":"video-1"}'
    monkeypatch.setattr(settings, "CLOUDFLARE_STREAM_WEBHOOK_SECRET", secret)

    stale = _signature(body, secret, int(time.time()) - 301, "hex")
    invalid = _signature(body, "wrong-secret", int(time.time()), "hex")

    assert not _webhook_is_valid(body, stale)
    assert not _webhook_is_valid(body, invalid)
