"""Loopback development Google OIDC, with browser-bound, one-time handoff."""
import base64
import hashlib
import hmac
import os
import secrets
import threading
import time
from dataclasses import dataclass
from typing import Generic, TypeVar
from urllib.parse import urlencode

import httpx
from dotenv import load_dotenv
from google.auth.transport.requests import Request
from google.oauth2 import id_token

from app.core.database import ROOT
from .application import normalize_email

WEB_ORIGIN = "http://localhost:7357"
CALLBACK = "http://localhost:8010/api/v1/auth/google/callback"
AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth"
TOKEN_URL = "https://oauth2.googleapis.com/token"
T = TypeVar("T")


@dataclass(frozen=True)
class GoogleConfig:
    client_id: str
    client_secret: str


def google_config() -> GoogleConfig | None:
    load_dotenv(ROOT / ".env", override=False)
    client_id = os.environ.get("ORDIX_GOOGLE_CLIENT_ID", "").strip()
    client_secret = os.environ.get("ORDIX_GOOGLE_CLIENT_SECRET", "").strip()
    if not client_id or not client_secret:
        return None
    return GoogleConfig(client_id, client_secret)


@dataclass(frozen=True)
class Attempt:
    nonce: str
    verifier: str
    client_id: str


@dataclass(frozen=True)
class GoogleIdentity:
    subject: str
    email: str
    name: str


class OneTimeStore(Generic[T]):
    """Single-process development only, with bounded size and TTL."""

    def __init__(self, ttl: int, limit: int = 512):
        self.ttl = ttl
        self.limit = limit
        self.items: dict[str, tuple[float, T]] = {}
        self.lock = threading.Lock()

    def put(self, value: T) -> str:
        key = secrets.token_urlsafe(32)
        now = time.monotonic()
        with self.lock:
            self.items = {k: v for k, v in self.items.items() if v[0] > now}
            if len(self.items) >= self.limit:
                raise RuntimeError("Google sign-in temporarily busy")
            self.items[key] = (now + self.ttl, value)
        return key

    def take(self, key: str) -> T | None:
        with self.lock:
            item = self.items.pop(key, None)
        if item is None or item[0] <= time.monotonic():
            return None
        return item[1]


attempts: OneTimeStore[Attempt] = OneTimeStore(ttl=600)
handoffs: OneTimeStore[GoogleIdentity] = OneTimeStore(ttl=60)


def start_google(config: GoogleConfig) -> tuple[str, str]:
    attempt = Attempt(secrets.token_urlsafe(32), secrets.token_urlsafe(48), config.client_id)
    state = attempts.put(attempt)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(attempt.verifier.encode()).digest()).decode().rstrip("=")
    return state, AUTH_URL + "?" + urlencode({
        "client_id": config.client_id,
        "redirect_uri": CALLBACK,
        "response_type": "code",
        "scope": "openid email profile",
        "state": state,
        "nonce": attempt.nonce,
        "code_challenge": challenge,
        "code_challenge_method": "S256",
        "prompt": "select_account",
    })


def validated_identity(claims: dict, nonce: str) -> GoogleIdentity:
    actual_nonce = claims.get("nonce")
    if not isinstance(actual_nonce, str) or not hmac.compare_digest(actual_nonce, nonce):
        raise ValueError("Invalid nonce")
    if claims.get("email_verified") is not True:
        raise ValueError("Unverified Google email")
    subject = claims.get("sub")
    email = claims.get("email")
    if not isinstance(subject, str) or not 1 <= len(subject) <= 255 or not isinstance(email, str):
        raise ValueError("Invalid Google identity")
    name = claims.get("name")
    normalized_email = normalize_email(email)
    if not isinstance(name, str) or not name.strip():
        name = normalized_email.split("@", 1)[0]
    return GoogleIdentity(subject, normalized_email, name.strip()[:120])


def exchange_google(config: GoogleConfig, attempt: Attempt, code: str) -> GoogleIdentity:
    if attempt.client_id != config.client_id:
        raise ValueError("OAuth configuration changed")
    with httpx.Client(timeout=15, follow_redirects=False) as client:
        response = client.post(TOKEN_URL, data={
            "client_id": config.client_id,
            "client_secret": config.client_secret,
            "redirect_uri": CALLBACK,
            "grant_type": "authorization_code",
            "code": code,
            "code_verifier": attempt.verifier,
        })
        response.raise_for_status()
        token = response.json()["id_token"]
    transport = Request()

    def request(url, method="GET", **kwargs):
        kwargs["timeout"] = 10
        return transport(url, method=method, **kwargs)

    # google-auth validates signature, issuer, audience and token expiration.
    claims = id_token.verify_oauth2_token(token, request, audience=config.client_id)
    return validated_identity(claims, attempt.nonce)
