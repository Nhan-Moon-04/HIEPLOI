from datetime import datetime, timezone
from typing import Optional
from fastapi import Depends, HTTPException, Request, status
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, update
from app.database import get_db
from app.models.user import AppUser, UserRole
from app.models.session import UserSession
from app.utils.security import decode_token, get_client_ip

security = HTTPBearer()
_SESSION_TOUCH_INTERVAL_SECONDS = 60


def _utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


async def authenticate_access_token(
    token: str,
    db: AsyncSession,
    request: Optional[Request] = None,
) -> AppUser:
    """
    Xác thực JWT access token + ràng buộc toàn vẹn phiên trong DB (is_active + chưa hết hạn).
    Dùng chung cho HTTP Bearer, WebSocket và tải file bảo mật.
    """
    payload = decode_token(token)
    if payload is None or payload.get("type") != "access":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token không hợp lệ hoặc đã hết hạn",
        )

    raw_user_id = payload.get("sub")
    session_id = payload.get("sid")
    try:
        user_id = int(raw_user_id)
    except (TypeError, ValueError):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token không hợp lệ")

    # Ràng buộc bắt buộc session_id: từ chối token không gắn phiên hợp lệ trong DB
    if not session_id:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Phiên đăng nhập không hợp lệ, vui lòng đăng nhập lại",
        )

    now = _utcnow()
    sess_result = await db.execute(
        select(UserSession).where(
            UserSession.id == session_id,
            UserSession.user_id == user_id,
            UserSession.is_active == True,
        )
    )
    session = sess_result.scalar_one_or_none()
    if session is None or (session.expires_at and session.expires_at < now):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Phiên đăng nhập đã hết hạn hoặc bị thu hồi",
        )

    # Giảm tải DB write: chỉ cập nhật last_active_at mỗi 60 giây hoặc khi IP thay đổi
    if request is not None:
        current_ip = get_client_ip(request)
        elapsed = (now - session.last_active_at).total_seconds() if session.last_active_at else 999
        ip_changed = bool(current_ip and current_ip != "unknown" and current_ip != session.ip_address)
        if elapsed >= _SESSION_TOUCH_INTERVAL_SECONDS or ip_changed:
            update_vals = {"last_active_at": now}
            if current_ip and current_ip != "unknown":
                update_vals["ip_address"] = current_ip
            await db.execute(
                update(UserSession)
                .where(UserSession.id == session_id)
                .values(**update_vals)
            )
            await db.commit()

    result = await db.execute(select(AppUser).where(AppUser.id == user_id))
    user = result.scalar_one_or_none()

    if user is None or not user.is_active:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Người dùng không tồn tại hoặc bị vô hiệu",
        )

    return user


async def get_current_user(
    request: Request,
    credentials: HTTPAuthorizationCredentials = Depends(security),
    db: AsyncSession = Depends(get_db),
) -> AppUser:
    return await authenticate_access_token(credentials.credentials, db, request=request)


def require_roles(*roles: UserRole):
    """Decorator yêu cầu role cụ thể"""
    async def role_checker(current_user: AppUser = Depends(get_current_user)) -> AppUser:
        if current_user.role not in roles:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Bạn không có quyền truy cập chức năng này.",
            )
        return current_user
    return role_checker
