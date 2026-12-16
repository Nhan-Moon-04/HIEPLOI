"""
Centralized Security & Data Integrity Guards for Hiệp Lợi HR System
Modeled after IMEX N (XNK) FileUploadValidator, FileService & AdminSecurityService:
- Strict file upload validation (size, extension allowlist, dangerous blocklist, magic bytes)
- Path-traversal containment (realpath boundary check)
- SHA-256 backup/restore integrity checksum (backwards-compatible with legacy backups)
- Password reset origin allowlist validation (prevents Host/Origin Header Injection)
- Strict IP address validation
"""
import hashlib
import ipaddress
import json
import os
import re
from typing import Iterable, Optional, Set, Tuple
from urllib.parse import urlparse
from fastapi import HTTPException

# Limits
MAX_EXCEL_UPLOAD_BYTES = 20 * 1024 * 1024   # 20 MB for attendance/salary/union/schedule imports
MAX_CHAT_UPLOAD_BYTES = 30 * 1024 * 1024    # 30 MB for chat attachments
MAX_BACKUP_UPLOAD_BYTES = 50 * 1024 * 1024  # 50 MB for JSON restore files

DANGEROUS_EXTENSIONS: Set[str] = {
    ".exe", ".dll", ".bat", ".cmd", ".ps1", ".sh", ".msi", ".vbs",
    ".js", ".mjs", ".cjs", ".html", ".htm", ".xhtml", ".svg", ".svgz",
    ".php", ".phtml", ".asp", ".aspx", ".jsp", ".jar", ".war",
    ".py", ".rb", ".pl", ".com", ".scr", ".hta", ".reg", ".lnk",
}

EXCEL_IMPORT_EXTENSIONS: Set[str] = {".xlsx", ".xls", ".csv"}
EXCEL_ONLY_EXTENSIONS: Set[str] = {".xlsx", ".xls"}
XLS_ONLY_EXTENSIONS: Set[str] = {".xls", ".xlsx"}
JSON_BACKUP_EXTENSIONS: Set[str] = {".json"}

CHAT_SAFE_IMAGE_EXTENSIONS: Set[str] = {".jpg", ".jpeg", ".png", ".gif", ".webp"}
CHAT_ALLOWED_EXTENSIONS: Set[str] = CHAT_SAFE_IMAGE_EXTENSIONS | {
    ".pdf", ".doc", ".docx", ".xls", ".xlsx", ".txt", ".csv", ".zip", ".rar",
}

CHAT_EXT_TO_MIME = {
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".png": "image/png",
    ".gif": "image/gif",
    ".webp": "image/webp",
    ".pdf": "application/pdf",
    ".doc": "application/msword",
    ".docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    ".xls": "application/vnd.ms-excel",
    ".xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    ".txt": "text/plain",
    ".csv": "text/csv",
    ".zip": "application/zip",
    ".rar": "application/x-rar-compressed",
}

_SAFE_NAME_RE = re.compile(r"[^A-Za-z0-9._\- ]+")


def sanitize_filename(original_name: Optional[str], expected_ext: Optional[str] = None) -> str:
    """Strip path components and unsafe characters from an uploaded filename."""
    raw = os.path.basename((original_name or "file").strip().replace("\\", "/"))
    stem, ext = os.path.splitext(raw)
    final_ext = (expected_ext if expected_ext is not None else ext).lower()
    cleaned = _SAFE_NAME_RE.sub("_", stem).strip(" ._")
    while ".." in cleaned:
        cleaned = cleaned.replace("..", "_")
    if not cleaned:
        cleaned = "file"
    if len(cleaned) > 100:
        cleaned = cleaned[:100].rstrip(" ._")
    return f"{cleaned}{final_ext}"


def _is_safe_text_prefix(header: bytes) -> bool:
    if b"\x00" in header:
        # Allow UTF-16 BOM for legacy CSV exports
        if not (header.startswith(b"\xff\xfe") or header.startswith(b"\xfe\xff")):
            return False
    try:
        sample = header.decode("utf-8", errors="ignore").lower()
    except Exception:
        return False
    for forbidden in ("<script", "<!doctype html", "<html", "<svg", "javascript:"):
        if forbidden in sample:
            return False
    return True


def verify_magic_bytes(content: bytes, ext: str) -> bool:
    """Verify file signature matches its declared extension and is not an executable/script."""
    if not content:
        return False
    header = content[:512]
    n = len(header)

    # Always block PE (MZ), ELF, Mach-O, and #! shell scripts
    if n >= 2 and header[:2] == b"MZ":
        return False
    if n >= 4 and header[:4] == b"\x7fELF":
        return False
    if n >= 2 and header[:2] == b"#!":
        return False

    if ext == ".pdf":
        return header.startswith(b"%PDF-")
    if ext in (".xlsx", ".docx", ".zip"):
        return n >= 4 and header[:2] == b"PK" and header[2] in (3, 5, 7) and header[3] in (4, 6, 8)
    if ext in (".xls", ".doc"):
        # OLE2 Compound Document, OOXML ZIP (some devices export .xlsx renamed .xls), or SpreadsheetML XML
        is_ole2 = header.startswith(b"\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1")
        is_zip = n >= 4 and header[:2] == b"PK" and header[2] in (3, 5) and header[3] in (4, 6)
        is_xml = header.lstrip(b"\xef\xbb\xbf \t\r\n").startswith(b"<") and _is_safe_text_prefix(header)
        return is_ole2 or is_zip or is_xml
    if ext == ".png":
        return header.startswith(b"\x89PNG\r\n\x1a\n")
    if ext in (".jpg", ".jpeg"):
        return header.startswith(b"\xff\xd8\xff")
    if ext == ".gif":
        return header.startswith(b"GIF87a") or header.startswith(b"GIF89a")
    if ext == ".webp":
        return n >= 12 and header[:4] == b"RIFF" and header[8:12] == b"WEBP"
    if ext == ".rar":
        return header.startswith(b"Rar!\x1a\x07")
    if ext in (".csv", ".txt"):
        return _is_safe_text_prefix(header)
    if ext == ".json":
        stripped = header.lstrip(b"\xef\xbb\xbf \t\r\n")
        return stripped.startswith((b"{", b"[")) and _is_safe_text_prefix(header)

    return False


def validate_upload_bytes(
    content: bytes,
    original_filename: Optional[str],
    allowed_extensions: Iterable[str],
    max_bytes: int = MAX_EXCEL_UPLOAD_BYTES,
) -> Tuple[str, str]:
    """
    Validate uploaded bytes against size limit, filename safety, extension allowlist & magic bytes.
    Returns (safe_filename, lower_ext). Raises HTTPException(400/413) on failure.
    """
    if not content:
        raise HTTPException(status_code=400, detail="Tệp tải lên rỗng hoặc không hợp lệ.")
    if len(content) > max_bytes:
        max_mb = max(1, max_bytes // (1024 * 1024))
        raise HTTPException(
            status_code=413,
            detail=f"Dung lượng tệp vượt quá giới hạn tối đa {max_mb}MB.",
        )

    raw_name = (original_filename or "").strip()
    if not raw_name or "\x00" in raw_name or ".." in raw_name:
        raise HTTPException(status_code=400, detail="Tên tệp không hợp lệ.")

    base_name = os.path.basename(raw_name.replace("\\", "/"))
    ext = os.path.splitext(base_name)[1].lower()

    if not ext or ext in DANGEROUS_EXTENSIONS:
        raise HTTPException(
            status_code=400,
            detail=f"Định dạng tệp '{ext or '(không rõ)'}' không được phép tải lên vì lý do bảo mật.",
        )

    allowed_set = {e.lower() for e in allowed_extensions}
    if ext not in allowed_set:
        allowed_str = ", ".join(sorted(allowed_set))
        raise HTTPException(
            status_code=400,
            detail=f"Định dạng tệp không được hỗ trợ. Chỉ chấp nhận: {allowed_str}.",
        )

    if not verify_magic_bytes(content, ext):
        raise HTTPException(
            status_code=400,
            detail=f"Nội dung tệp không khớp với định dạng '{ext}' hoặc chứa dữ liệu không an toàn.",
        )

    return sanitize_filename(base_name, ext), ext


def resolve_safe_path(base_dir: str, filename: str) -> str:
    """
    Strictly resolve a filename inside base_dir without allowing directory traversal.
    Raises HTTPException(400) if path escapes base_dir.
    """
    if not filename or "\x00" in filename or "/" in filename or "\\" in filename or ".." in filename:
        raise HTTPException(status_code=400, detail="Tên tệp không hợp lệ.")

    base_real = os.path.realpath(base_dir)
    candidate = os.path.realpath(os.path.join(base_real, filename))
    if os.path.commonpath([base_real, candidate]) != base_real or candidate == base_real:
        raise HTTPException(status_code=400, detail="Đường dẫn tệp không hợp lệ.")
    return candidate


def compute_backup_checksum(tables_data: dict) -> str:
    """Deterministic SHA-256 hex digest over backup tables payload for tamper/corruption detection."""
    canonical = json.dumps(tables_data, sort_keys=True, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    return hashlib.sha256(canonical).hexdigest()


def verify_backup_checksum(backup_payload: dict) -> bool:
    """
    Verify backup integrity_sha256 if present.
    Legacy backups without integrity_sha256 remain supported for backwards compatibility.
    """
    expected = backup_payload.get("integrity_sha256")
    if not expected:
        return True
    if not isinstance(expected, str):
        return False
    actual = compute_backup_checksum(backup_payload.get("tables", {}))
    import hmac
    return hmac.compare_digest(expected.strip().lower(), actual.lower())


def is_valid_ip(value: Optional[str]) -> bool:
    if not value:
        return False
    try:
        ipaddress.ip_address(value.strip())
        return True
    except ValueError:
        return False


def _is_private_or_loopback_host(host: str) -> bool:
    if not host:
        return False
    lower = host.lower()
    if lower in ("localhost", "127.0.0.1", "::1"):
        return True
    try:
        ip_obj = ipaddress.ip_address(lower)
        return ip_obj.is_private or ip_obj.is_loopback
    except ValueError:
        return False


def resolve_safe_frontend_origin(
    http_origin: Optional[str],
    referer: Optional[str],
    body_origin: Optional[str],
    default_frontend_url: str,
    extra_allowed_origins: Optional[Iterable[str]] = None,
) -> str:
    """
    Resolve a safe frontend origin for password-reset links.
    Blocks arbitrary external Host/Origin injection while still allowing:
    - configured FRONTEND_URL
    - configured ALLOWED_ORIGINS
    - localhost / private LAN IPs (for internal Wi-Fi deployments)
    """
    default_clean = (default_frontend_url or "http://localhost:5173").rstrip("/")
    allowed_exact = {default_clean.lower()}
    if extra_allowed_origins:
        for orig in extra_allowed_origins:
            if orig and orig.strip():
                allowed_exact.add(orig.strip().rstrip("/").lower())

    candidates = []
    if http_origin:
        candidates.append(http_origin.strip())
    if referer:
        p = urlparse(referer.strip())
        if p.scheme in ("http", "https") and p.netloc:
            candidates.append(f"{p.scheme}://{p.netloc}")
    if body_origin:
        candidates.append(body_origin.strip())

    for cand in candidates:
        p = urlparse(cand)
        if p.scheme not in ("http", "https") or not p.netloc:
            continue
        normalized = f"{p.scheme}://{p.netloc}".rstrip("/")
        if normalized.lower() in allowed_exact:
            return normalized
        if p.hostname and _is_private_or_loopback_host(p.hostname):
            return normalized

    return default_clean
