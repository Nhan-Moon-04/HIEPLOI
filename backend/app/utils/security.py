from datetime import datetime, timedelta, timezone
from typing import Optional
import hmac
import secrets
from jose import JWTError, jwt
import bcrypt
from fastapi import Request
from app.config import get_settings
from app.utils.security_guards import is_valid_ip

settings = get_settings()

# Constant-time dummy bcrypt hash to mitigate username enumeration timing oracle (ref: XNK AuthService)
DUMMY_PASSWORD_HASH: str = bcrypt.hashpw(b"hieploi-dummy-timing-guard", bcrypt.gensalt()).decode("utf-8")


def verify_password(plain_password: str, hashed_password: str) -> bool:
    if not plain_password or not hashed_password:
        return False
    try:
        return bcrypt.checkpw(
            plain_password.encode("utf-8"),
            hashed_password.encode("utf-8"),
        )
    except Exception:
        return False


def get_password_hash(password: str) -> str:
    return bcrypt.hashpw(
        password.encode("utf-8"),
        bcrypt.gensalt(),
    ).decode("utf-8")


def generate_secure_otp() -> str:
    """Sinh mã OTP 6 chữ số an toàn bằng CSPRNG (secrets)."""
    return f"{secrets.randbelow(900000) + 100000:06d}"


def verify_otp_constant_time(expected: Optional[str], candidate: Optional[str]) -> bool:
    """So sánh mã OTP chống timing attack."""
    if not expected or not candidate:
        return False
    return hmac.compare_digest(str(expected).strip(), str(candidate).strip())


def create_access_token(data: dict, expires_delta: Optional[timedelta] = None) -> str:
    """Tạo JWT access token, nhúng session_id để validate với DB."""
    to_encode = data.copy()
    expire = datetime.now(timezone.utc) + (
        expires_delta or timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)
    )
    to_encode.update({"exp": expire, "type": "access"})
    return jwt.encode(to_encode, settings.SECRET_KEY, algorithm=settings.ALGORITHM)


def create_refresh_token(data: dict) -> str:
    to_encode = data.copy()
    expire = datetime.now(timezone.utc) + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS)
    to_encode.update({"exp": expire, "type": "refresh"})
    return jwt.encode(to_encode, settings.SECRET_KEY, algorithm=settings.ALGORITHM)


def decode_token(token: str) -> Optional[dict]:
    if not token:
        return None
    try:
        payload = jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
        return payload
    except JWTError:
        return None


def get_rate_limit_ip(request: Request) -> str:
    """
    Lấy IP tin cậy cho Rate Limiter / chống brute-force.
    KHÔNG tin header X-Client-Public-IP do client tự gửi (tránh giả mạo để vượt rate limit).
    """
    cf_ip = request.headers.get("cf-connecting-ip")
    if cf_ip and is_valid_ip(cf_ip):
        return cf_ip.strip()

    x_real_ip = request.headers.get("x-real-ip")
    if x_real_ip and is_valid_ip(x_real_ip):
        return x_real_ip.strip()

    x_forwarded_for = request.headers.get("x-forwarded-for")
    if x_forwarded_for:
        first_ip = x_forwarded_for.split(",")[0].strip()
        if is_valid_ip(first_ip):
            return first_ip

    if request.client and request.client.host and is_valid_ip(request.client.host):
        return request.client.host
    return "unknown"


def get_client_ip(request: Request) -> str:
    """Lấy IP client có kiểm tra cú pháp IPv4/IPv6 hợp lệ (chống header injection)."""
    # Ưu tiên proxy/CDN thực tế trước, chỉ dùng X-Client-Public-IP khi kết nối từ LAN nội bộ & IP hợp lệ
    trusted_ip = get_rate_limit_ip(request)
    x_client_public_ip = request.headers.get("x-client-public-ip")
    if x_client_public_ip and is_valid_ip(x_client_public_ip):
        try:
            import ipaddress
            if trusted_ip == "unknown" or ipaddress.ip_address(trusted_ip).is_private or ipaddress.ip_address(trusted_ip).is_loopback:
                return x_client_public_ip.strip()
        except ValueError:
            pass
    return trusted_ip

