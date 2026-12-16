"""
Automated Security & Data Integrity Verification Suite for Hiệp Lợi HR Backend.
Verifies all hardening controls without mutating production database data.
"""
import asyncio
import os
import sys
import tempfile

# Ensure backend root is importable
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from fastapi import HTTPException

from app.main import app
from app.utils.security import (
    create_access_token,
    decode_token,
    generate_secure_otp,
    verify_otp_constant_time,
    verify_password,
    DUMMY_PASSWORD_HASH,
)
from app.utils.security_guards import (
    validate_upload_bytes,
    resolve_safe_path,
    compute_backup_checksum,
    verify_backup_checksum,
    resolve_safe_frontend_origin,
    is_valid_ip,
    CHAT_ALLOWED_EXTENSIONS,
    EXCEL_IMPORT_EXTENSIONS,
    MAX_CHAT_UPLOAD_BYTES,
)


def _assert_raises_http(fn, expected_status):
    try:
        fn()
    except HTTPException as exc:
        assert exc.status_code == expected_status, f"Expected HTTP {expected_status}, got {exc.status_code}: {exc.detail}"
        return
    raise AssertionError(f"Expected HTTPException({expected_status}), but succeeded")


def test_file_upload_validator():
    # 1. Reject dangerous SVG (stored XSS)
    _assert_raises_http(
        lambda: validate_upload_bytes(b"<svg onload=alert(1)></svg>", "evil.svg", CHAT_ALLOWED_EXTENSIONS, MAX_CHAT_UPLOAD_BYTES),
        400,
    )
    # 2. Reject Windows EXE renamed to .png (magic byte check)
    _assert_raises_http(
        lambda: validate_upload_bytes(b"MZ\x90\x00\x03\x00\x00\x00", "fake.png", CHAT_ALLOWED_EXTENSIONS, MAX_CHAT_UPLOAD_BYTES),
        400,
    )
    # 3. Reject HTML disguised as .csv
    _assert_raises_http(
        lambda: validate_upload_bytes(b"<html><script>alert(1)</script></html>", "data.csv", EXCEL_IMPORT_EXTENSIONS),
        400,
    )
    # 4. Reject path traversal filename
    _assert_raises_http(
        lambda: validate_upload_bytes(b"\x89PNG\r\n\x1a\n" + b"\x00" * 16, "../../etc/passwd.png", CHAT_ALLOWED_EXTENSIONS),
        400,
    )
    # 5. Reject oversized payload
    _assert_raises_http(
        lambda: validate_upload_bytes(b"\x89PNG\r\n\x1a\n" + b"\x00" * 1024, "big.png", CHAT_ALLOWED_EXTENSIONS, max_bytes=512),
        413,
    )
    # 6. Accept legitimate PNG
    safe_name, ext = validate_upload_bytes(b"\x89PNG\r\n\x1a\n" + b"\x00" * 32, "anh cham cong.PNG", CHAT_ALLOWED_EXTENSIONS)
    assert ext == ".png" and safe_name.endswith(".png")
    # 7. Accept legitimate XLSX (ZIP header)
    safe_xlsx, ext_xlsx = validate_upload_bytes(b"PK\x03\x04" + b"\x00" * 32, "chamcong.xlsx", EXCEL_IMPORT_EXTENSIONS)
    assert ext_xlsx == ".xlsx" and safe_xlsx == "chamcong.xlsx"


def test_path_traversal_guard():
    with tempfile.TemporaryDirectory() as tmp:
        safe = resolve_safe_path(tmp, "abc123.png")
        assert os.path.dirname(safe) == os.path.realpath(tmp)
        for bad in ("../secret.txt", "..\\secret.txt", "sub/file.png", "a\x00b.png", "..", "."):
            _assert_raises_http(lambda b=bad: resolve_safe_path(tmp, b), 400)


def test_backup_checksum_integrity():
    tables = {"employees": [{"id": 1, "name": "Nguyen Van A"}], "departments": [{"id": 1, "code": "VP"}]}
    digest = compute_backup_checksum(tables)
    assert len(digest) == 64
    assert verify_backup_checksum({"tables": tables, "integrity_sha256": digest}) is True
    # Tampered data MUST fail verification
    tampered = {"employees": [{"id": 1, "name": "Tampered"}], "departments": [{"id": 1, "code": "VP"}]}
    assert verify_backup_checksum({"tables": tampered, "integrity_sha256": digest}) is False
    # Legacy backup without checksum stays backwards-compatible
    assert verify_backup_checksum({"tables": tables}) is True


def test_reset_origin_injection_guard():
    # External malicious origin MUST fall back to trusted default
    origin = resolve_safe_frontend_origin(
        http_origin="https://evil-phishing.com",
        referer="https://evil-phishing.com/login",
        body_origin="https://attacker.io",
        default_frontend_url="https://hr.hieploi.vn",
    )
    assert origin == "https://hr.hieploi.vn"

    # Configured default origin is allowed
    assert resolve_safe_frontend_origin(
        http_origin="https://hr.hieploi.vn",
        referer=None,
        body_origin=None,
        default_frontend_url="https://hr.hieploi.vn",
    ) == "https://hr.hieploi.vn"

    # Private LAN IP is allowed for office Wi-Fi deployments
    assert resolve_safe_frontend_origin(
        http_origin="http://192.168.1.50:5173",
        referer=None,
        body_origin=None,
        default_frontend_url="http://localhost:5173",
    ) == "http://192.168.1.50:5173"


def test_crypto_and_ip_helpers():
    otp = generate_secure_otp()
    assert len(otp) == 6 and otp.isdigit()
    assert verify_otp_constant_time(otp, otp) is True
    assert verify_otp_constant_time(otp, "000000" if otp != "000000" else "111111") is False
    assert verify_password("wrong", DUMMY_PASSWORD_HASH) is False
    assert is_valid_ip("192.168.1.10") is True
    assert is_valid_ip("2001:db8::1") is True
    assert is_valid_ip("1.2.3.4; DROP TABLE users;") is False
    assert is_valid_ip("unknown") is False


def _asgi_request(method: str, path: str, headers=None, body: bytes = b""):
    """Lightweight zero-dependency ASGI caller to verify live FastAPI middleware & routes."""
    raw_headers = [(k.lower().encode(), v.encode()) for k, v in (headers or {}).items()]
    scope = {
        "type": "http",
        "asgi": {"version": "3.0"},
        "http_version": "1.1",
        "method": method,
        "scheme": "http",
        "path": path,
        "raw_path": path.encode(),
        "query_string": b"",
        "headers": raw_headers,
        "client": ("127.0.0.1", 50000),
        "server": ("127.0.0.1", 8000),
    }
    sent = False
    status_code = None
    resp_headers = {}
    chunks = []

    async def receive():
        nonlocal sent
        if not sent:
            sent = True
            return {"type": "http.request", "body": body, "more_body": False}
        return {"type": "http.disconnect"}

    async def send(message):
        nonlocal status_code
        if message["type"] == "http.response.start":
            status_code = message["status"]
            for k, v in message.get("headers", []):
                resp_headers[k.decode().lower()] = v.decode()
        elif message["type"] == "http.response.body":
            chunks.append(message.get("body", b""))

    asyncio.run(app(scope, receive, send))
    return status_code, resp_headers, b"".join(chunks)


def test_http_middleware_and_auth_enforcement():
    # 1. Health endpoint responds with hardened security headers
    code, hdrs, _ = _asgi_request("GET", "/api/health")
    assert code == 200, f"Expected 200, got {code}"
    assert hdrs.get("x-content-type-options") == "nosniff"
    assert hdrs.get("x-frame-options") == "DENY"
    assert hdrs.get("referrer-policy") == "strict-origin-when-cross-origin"
    assert hdrs.get("x-permitted-cross-domain-policies") == "none"

    # 2. Chat file endpoint MUST reject unauthenticated access (previously wide open!)
    code_file, _, _ = _asgi_request("GET", "/api/chat/files/anyfile.png")
    assert code_file == 401, f"Expected 401, got {code_file}"

    # 3. Chat file path traversal MUST be rejected
    code_trav, _, _ = _asgi_request("GET", "/api/chat/files/..%2F..%2F.env")
    assert code_trav in (400, 401, 404), f"Expected 400/401/404, got {code_trav}"

    # 4. Access token missing 'sid' MUST be rejected (cannot bypass session revocation!)
    tok_no_sid = create_access_token({"sub": "1", "role": "admin"})
    assert decode_token(tok_no_sid)["sub"] == "1"
    code_nosid, hdrs_auth, _ = _asgi_request("GET", "/api/auth/me", headers={"Authorization": f"Bearer {tok_no_sid}"})
    assert code_nosid == 401, f"Expected 401, got {code_nosid}"

    # 5. Auth endpoint MUST send no-store cache headers
    assert "no-store" in (hdrs_auth.get("cache-control") or "")

    # 6. Oversized Content-Length header MUST be rejected with HTTP 413
    code_big, _, _ = _asgi_request("POST", "/api/auth/login", headers={"Content-Length": str(60 * 1024 * 1024)}, body=b"{}")
    assert code_big == 413, f"Expected 413, got {code_big}"


if __name__ == "__main__":
    tests = [
        test_file_upload_validator,
        test_path_traversal_guard,
        test_backup_checksum_integrity,
        test_reset_origin_injection_guard,
        test_crypto_and_ip_helpers,
        test_http_middleware_and_auth_enforcement,
    ]
    for t in tests:
        t()
        print(f"[PASS] {t.__name__}")
    print(f"\nALL {len(tests)}/{len(tests)} SECURITY & INTEGRITY TESTS PASSED!")
