from datetime import datetime, timedelta, timezone
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, Request, BackgroundTasks, status
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, update
from app.database import get_db
from app.models.user import AppUser, UserRole
from app.models.session import UserSession
from app.models.auth_tokens import OtpCode
from app.schemas.user import (
    LoginRequest, TokenResponse, UserResponse, UserCreate,
    UserProfileUpdate, ChangePasswordRequest, SessionResponse,
    CompleteSetupRequest,
)
from app.utils.security import (
    verify_password, get_password_hash,
    create_access_token, create_refresh_token, decode_token,
    get_client_ip, generate_secure_otp, DUMMY_PASSWORD_HASH,
)
from app.utils.audit_helper import log_audit
from app.middleware.auth import get_current_user, require_roles
from app.config import get_settings
import uuid

settings = get_settings()
router = APIRouter(prefix="/auth", tags=["Authentication"])


def _utcnow() -> datetime:
    """Naive UTC datetime — tương thích TIMESTAMP WITHOUT TIME ZONE của PostgreSQL"""
    return datetime.now(timezone.utc).replace(tzinfo=None)


def _parse_device_name(user_agent: str) -> str:
    """Tạo tên thiết bị thân thiện từ User-Agent"""
    ua = user_agent or ""
    if "iPhone" in ua or "iPad" in ua:
        os_part = "iOS"
    elif "Android" in ua:
        os_part = "Android"
    elif "Windows" in ua:
        os_part = "Windows"
    elif "Mac" in ua:
        os_part = "macOS"
    elif "Linux" in ua:
        os_part = "Linux"
    else:
        os_part = "Unknown OS"

    if "Chrome" in ua and "Edg" not in ua and "OPR" not in ua:
        browser = "Chrome"
    elif "Firefox" in ua:
        browser = "Firefox"
    elif "Safari" in ua and "Chrome" not in ua:
        browser = "Safari"
    elif "Edg" in ua:
        browser = "Edge"
    elif "OPR" in ua or "Opera" in ua:
        browser = "Opera"
    else:
        browser = "Browser"

    return f"{browser} / {os_part}"


# ─────────────────────────────────────────────────────────────────────────────
# Login
# ─────────────────────────────────────────────────────────────────────────────
@router.post("/login")
async def login(
    request: LoginRequest,
    req: Request,
    background_tasks: BackgroundTasks,
    db: AsyncSession = Depends(get_db),
):
    """Đăng nhập — khoá sau 5 lần sai, OTP nếu IP lạ"""
    result = await db.execute(
        select(AppUser).where(AppUser.username == request.username)
    )
    user = result.scalar_one_or_none()

    # ── Kiểm tra khoá tài khoản ──────────────────────────────────────────────
    if user and user.locked_until and user.locked_until > _utcnow():
        remain_secs = int((user.locked_until - _utcnow()).total_seconds())
        remain_mins = max(1, remain_secs // 60)
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail=f"Tài khoản tạm thời bị khoá do nhập sai quá nhiều lần. Thử lại sau {remain_mins} phút.",
            headers={"X-Lockout-Seconds": str(remain_secs)},
        )

    # ── Xác thực thông tin đăng nhập (chống timing oracle bằng dummy hash) ───
    if not user:
        verify_password(request.password, DUMMY_PASSWORD_HASH)
        wrong_password = True
    else:
        wrong_password = not verify_password(request.password, user.password_hash)

    if wrong_password:
        # Tăng attempt nếu user tồn tại
        if user:
            user.login_attempts = (user.login_attempts or 0) + 1
            if user.login_attempts >= settings.MAX_LOGIN_ATTEMPTS:
                user.locked_until = _utcnow() + timedelta(minutes=settings.LOCKOUT_MINUTES)
                await log_audit(
                    db, "app_users", user.id, "LOCKOUT", user.username,
                    notes=f"Tài khoản bị khóa {settings.LOCKOUT_MINUTES} phút do nhập sai mật khẩu ({get_client_ip(req)})"
                )
                await db.commit()
                raise HTTPException(
                    status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                    detail=f"Tài khoản bị khoá {settings.LOCKOUT_MINUTES} phút do nhập sai {settings.MAX_LOGIN_ATTEMPTS} lần liên tiếp.",
                    headers={"X-Lockout-Seconds": str(settings.LOCKOUT_MINUTES * 60)},
                )
            remaining = settings.MAX_LOGIN_ATTEMPTS - user.login_attempts
            await db.commit()
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail=f"Mật khẩu không đúng. Còn {remaining} lần thử trước khi bị khoá.",
                headers={"X-Attempts-Remaining": str(remaining)},
            )
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Tên đăng nhập hoặc mật khẩu không đúng.",
        )

    if not user.is_active:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Tài khoản đã bị vô hiệu hóa.",
        )

    # Reset login_attempts sau khi đúng
    user.login_attempts = 0
    user.locked_until = None

    # ── Kiểm tra IP lạ / Thiết bị lạ → OTP ──────────────────────────────────────
    ip_address = get_client_ip(req)
    user_agent_raw = req.headers.get("user-agent", "")

    if user.email:
        known_session = None
        # 1. Kiểm tra theo device_id trước
        if request.device_id:
            known_dev_result = await db.execute(
                select(UserSession)
                .where(
                    UserSession.user_id == user.id,
                    UserSession.device_id == request.device_id,
                )
                .limit(1)
            )
            known_session = known_dev_result.scalar_one_or_none()

        # 2. Nếu không khớp device_id, kiểm tra xem IP này đã từng login thành công chưa (lịch sử)
        if not known_session and ip_address:
            known_ip_result = await db.execute(
                select(UserSession)
                .where(
                    UserSession.user_id == user.id,
                    UserSession.ip_address == ip_address,
                )
                .limit(1)
            )
            known_session = known_ip_result.scalar_one_or_none()

        # Nếu không tìm thấy phiên nào trước đó (cả device_id lẫn IP đều lạ)
        if not known_session:
            # Tìm xem có OTP nào chưa sử dụng và chưa hết hạn cho user này không (để tái sử dụng tránh gửi spam và lệch session)
            existing_otp_result = await db.execute(
                select(OtpCode)
                .where(
                    OtpCode.user_id == user.id,
                    OtpCode.purpose == "login_otp",
                    OtpCode.used == False,
                    OtpCode.expires_at > _utcnow(),
                )
                .order_by(OtpCode.created_at.desc())
                .limit(1)
            )
            existing_otp = existing_otp_result.scalar_one_or_none()

            OTP_RESEND_COOLDOWN = 120  # seconds — tránh Gmail chặn email trùng lặp

            if existing_otp:
                otp_obj = existing_otp
                otp_code = otp_obj.code
                otp_obj.expires_at = _utcnow() + timedelta(minutes=settings.OTP_EXPIRE_MINUTES)
                otp_obj.attempts = 0

                # Kiểm tra cooldown gửi email — chỉ gửi lại nếu đã qua 120s
                secs_since_sent = (
                    (_utcnow() - otp_obj.last_sent_at).total_seconds()
                    if otp_obj.last_sent_at else OTP_RESEND_COOLDOWN + 1
                )
                should_send_email = secs_since_sent >= OTP_RESEND_COOLDOWN
                if should_send_email:
                    otp_obj.last_sent_at = _utcnow()

                await db.commit()
                await db.refresh(otp_obj)
            else:
                # IP & Thiết bị lạ → tạo OTP mới bằng CSPRNG
                otp_code = generate_secure_otp()
                otp_obj = OtpCode(
                    user_id=user.id,
                    code=otp_code,
                    purpose="login_otp",
                    ip_address=ip_address,
                    expires_at=_utcnow() + timedelta(minutes=settings.OTP_EXPIRE_MINUTES),
                    last_sent_at=_utcnow(),
                )
                db.add(otp_obj)
                await db.commit()
                await db.refresh(otp_obj)
                should_send_email = True

            if should_send_email:
                from app.utils.email_service import send_otp_email
                send_otp_email(
                    user.email,
                    user.full_name or user.username,
                    otp_code,
                    ip_address,
                )

            # In OTP ra terminal khi đang ở chế độ DEBUG
            if settings.DEBUG:
                print("\n" + "="*60)
                print(f"[DEBUG MODE] OTP generated for {user.username} ({user.email}): {otp_code}")
                print("="*60 + "\n")

            resend_cooldown_secs = max(0, int(OTP_RESEND_COOLDOWN - (
                (_utcnow() - otp_obj.last_sent_at).total_seconds()
                if otp_obj.last_sent_at else 0
            )))
            return {
                "otp_required": True,
                "otp_session_id": str(otp_obj.id),
                "message": "Phát hiện đăng nhập từ thiết bị mới. Mã OTP đã được gửi về email của bạn.",
                "email_hint": user.email[:3] + "****@" + user.email.split("@")[-1] if user.email else None,
                "resend_cooldown_secs": resend_cooldown_secs,
            }

    # ── Login bình thường (IP quen / thiết bị quen hoặc không có email) ───────────
    session_id = str(uuid.uuid4())
    device_name = request.device_name or _parse_device_name(user_agent_raw)
    expires_at = _utcnow() + timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)

    session = UserSession(
        id=session_id,
        user_id=user.id,
        device_name=device_name,
        ip_address=ip_address,
        device_id=request.device_id,
        user_agent=user_agent_raw[:500],
        is_active=True,
        expires_at=expires_at,
    )
    db.add(session)
    await log_audit(
        db, "user_sessions", session_id, "LOGIN", user.username,
        notes=f"Đăng nhập thành công ({device_name} · IP: {ip_address})"
    )
    await db.commit()

    access_token = create_access_token(
        data={"sub": str(user.id), "role": user.role.value, "sid": session_id}
    )
    refresh_token = create_refresh_token(
        data={"sub": str(user.id), "sid": session_id}
    )

    return TokenResponse(
        access_token=access_token,
        refresh_token=refresh_token,
        user=UserResponse.model_validate(user),
        session_id=session_id,
    )


# ─────────────────────────────────────────────────────────────────────────────
# Logout (revoke session hiện tại)
# ─────────────────────────────────────────────────────────────────────────────
@router.post("/logout")
async def logout(
    req: Request,
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(get_current_user),
):
    """Đăng xuất — vô hiệu hóa session hiện tại"""
    from fastapi.security import HTTPBearer
    auth = req.headers.get("authorization", "")
    token = auth.removeprefix("Bearer ").strip()
    payload = decode_token(token)
    session_id = payload.get("sid") if payload else None

    if session_id:
        await db.execute(
            update(UserSession)
            .where(UserSession.id == session_id, UserSession.user_id == current_user.id)
            .values(is_active=False, revoked_at=_utcnow())
        )
        await log_audit(
            db, "user_sessions", session_id, "LOGOUT", current_user.username,
            notes=f"Đăng xuất hệ thống (IP: {get_client_ip(req)})"
        )
        await db.commit()

    return {"detail": "Đã đăng xuất thành công"}


# ─────────────────────────────────────────────────────────────────────────────
# Lấy danh sách sessions của user hiện tại
# ─────────────────────────────────────────────────────────────────────────────
@router.get("/sessions", response_model=List[SessionResponse])
async def get_sessions(
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(get_current_user),
):
    """Danh sách tất cả phiên đăng nhập (thiết bị) của tài khoản"""
    result = await db.execute(
        select(UserSession)
        .where(UserSession.user_id == current_user.id)
        .order_by(UserSession.last_active_at.desc())
    )
    sessions = result.scalars().all()
    return [SessionResponse.model_validate(s) for s in sessions]


# ─────────────────────────────────────────────────────────────────────────────
# Revoke một session cụ thể (đăng xuất thiết bị từ xa)
# ─────────────────────────────────────────────────────────────────────────────
@router.delete("/sessions/{session_id}")
async def revoke_session(
    session_id: str,
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(get_current_user),
):
    """Đăng xuất thiết bị từ xa — thu hồi session theo ID"""
    result = await db.execute(
        select(UserSession).where(
            UserSession.id == session_id,
            UserSession.user_id == current_user.id,
        )
    )
    session = result.scalar_one_or_none()
    if not session:
        raise HTTPException(status_code=404, detail="Không tìm thấy phiên đăng nhập")

    session.is_active = False
    session.revoked_at = _utcnow()
    await db.commit()
    return {"detail": "Đã đăng xuất thiết bị thành công"}


# ─────────────────────────────────────────────────────────────────────────────
# Revoke TẤT CẢ sessions ngoại trừ phiên hiện tại
# ─────────────────────────────────────────────────────────────────────────────
@router.delete("/sessions")
async def revoke_all_sessions(
    req: Request,
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(get_current_user),
):
    """Đăng xuất tất cả thiết bị khác (giữ lại phiên hiện tại)"""
    auth = req.headers.get("authorization", "")
    token = auth.removeprefix("Bearer ").strip()
    payload = decode_token(token)
    current_sid = payload.get("sid") if payload else None

    q = update(UserSession).where(
        UserSession.user_id == current_user.id,
        UserSession.is_active == True,
    )
    if current_sid:
        q = q.where(UserSession.id != current_sid)

    await db.execute(q.values(is_active=False, revoked_at=_utcnow()))
    await db.commit()
    return {"detail": "Đã đăng xuất tất cả thiết bị khác"}


# ─────────────────────────────────────────────────────────────────────────────
# Refresh token
# ─────────────────────────────────────────────────────────────────────────────
@router.post("/refresh", response_model=TokenResponse)
async def refresh_token(req: Request, db: AsyncSession = Depends(get_db)):
    """Refresh access token — dùng refresh_token, gia hạn session theo DB"""
    try:
        body = await req.json()
    except Exception:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Dữ liệu refresh token không hợp lệ")
    refresh_tok = body.get("refresh_token", "") if isinstance(body, dict) else ""

    payload = decode_token(refresh_tok)
    if payload is None or payload.get("type") != "refresh":
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Refresh token không hợp lệ")

    try:
        user_id = int(payload.get("sub"))
    except (TypeError, ValueError):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Refresh token không hợp lệ")
    session_id = payload.get("sid")
    if not session_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Phiên đăng nhập không hợp lệ")

    result = await db.execute(select(AppUser).where(AppUser.id == user_id))
    user = result.scalar_one_or_none()
    if not user or not user.is_active:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Người dùng không tồn tại")

    # Bắt buộc kiểm tra session còn active và chưa hết hạn trong DB
    now = _utcnow()
    sess_result = await db.execute(
        select(UserSession).where(
            UserSession.id == session_id,
            UserSession.user_id == user.id,
            UserSession.is_active == True,
        )
    )
    session = sess_result.scalar_one_or_none()
    if not session or (session.expires_at and session.expires_at < now):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Phiên đã hết hạn hoặc bị thu hồi")

    # Gia hạn session
    new_expires = now + timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)
    session.expires_at = new_expires
    session.last_active_at = now
    await db.commit()

    access_token = create_access_token(
        data={"sub": str(user.id), "role": user.role.value, "sid": session_id}
    )
    new_refresh_token = create_refresh_token(
        data={"sub": str(user.id), "sid": session_id}
    )

    return TokenResponse(
        access_token=access_token,
        refresh_token=new_refresh_token,
        user=UserResponse.model_validate(user),
        session_id=session_id,
    )


# ─────────────────────────────────────────────────────────────────────────────
# Me endpoints
# ─────────────────────────────────────────────────────────────────────────────
@router.get("/me", response_model=UserResponse)
async def get_me(current_user: AppUser = Depends(get_current_user)):
    """Lấy thông tin user hiện tại"""
    return UserResponse.model_validate(current_user)


@router.put("/me", response_model=UserResponse)
async def update_me(
    request: UserProfileUpdate,
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(get_current_user),
):
    """Cập nhật thông tin cá nhân (họ tên, email)"""
    if request.full_name is not None:
        current_user.full_name = request.full_name

    if request.email is not None:
        # Validate email cơ bản
        email = request.email.strip()
        if email and "@" not in email:
            raise HTTPException(status_code=400, detail="Email không hợp lệ")
        # Kiểm tra email đã dùng chưa (trừ chính mình)
        if email:
            dup = await db.execute(
                select(AppUser).where(AppUser.email == email, AppUser.id != current_user.id)
            )
            if dup.scalar_one_or_none():
                raise HTTPException(status_code=400, detail="Email này đã được sử dụng bởi tài khoản khác")
        current_user.email = email or None

    await db.commit()
    await db.refresh(current_user)
    return UserResponse.model_validate(current_user)


@router.put("/change-password")
async def change_password(
    request: ChangePasswordRequest,
    req: Request,
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(get_current_user),
):
    """Đổi mật khẩu — yêu cầu mật khẩu cũ đúng, thu hồi các phiên thiết bị khác & ghi audit log"""
    if not verify_password(request.old_password, current_user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Mật khẩu hiện tại không đúng",
        )
    if request.new_password != request.confirm_password:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Mật khẩu xác nhận không khớp",
        )
    if len(request.new_password) < 6:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Mật khẩu mới phải có ít nhất 6 ký tự",
        )
    if verify_password(request.new_password, current_user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Mật khẩu mới phải khác mật khẩu hiện tại",
        )
    current_user.password_hash = get_password_hash(request.new_password)

    # Thu hồi tất cả các phiên trên thiết bị khác (giữ nguyên phiên hiện tại)
    auth_hdr = req.headers.get("authorization", "")
    tok = auth_hdr.removeprefix("Bearer ").strip()
    payload = decode_token(tok)
    current_sid = payload.get("sid") if payload else None
    revoke_q = update(UserSession).where(
        UserSession.user_id == current_user.id,
        UserSession.is_active == True,
    )
    if current_sid:
        revoke_q = revoke_q.where(UserSession.id != current_sid)
    await db.execute(revoke_q.values(is_active=False, revoked_at=_utcnow()))

    await log_audit(
        db, "app_users", current_user.id, "CHANGE_PASSWORD", current_user.username,
        notes=f"Đổi mật khẩu & thu hồi phiên thiết bị khác (IP: {get_client_ip(req)})"
    )
    await db.commit()
    return {"detail": "Đổi mật khẩu thành công"}


@router.post("/complete-setup", response_model=UserResponse)
async def complete_setup(
    request: CompleteSetupRequest,
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(get_current_user),
):
    """Hoàn tất thông tin đăng nhập lần đầu (đổi mật khẩu + email)"""
    if len(request.password) < 6:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Mật khẩu mới phải có ít nhất 6 ký tự",
        )
    
    email = request.email.strip()
    if not email or "@" not in email:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Email không hợp lệ",
        )
        
    # Kiểm tra trùng email (trừ chính mình)
    dup = await db.execute(
        select(AppUser).where(AppUser.email == email, AppUser.id != current_user.id)
    )
    if dup.scalar_one_or_none():
        raise HTTPException(status_code=400, detail="Email này đã được sử dụng bởi tài khoản khác")

    current_user.password_hash = get_password_hash(request.password)
    current_user.email = email
    current_user.is_setup_completed = True
    
    await db.commit()
    await db.refresh(current_user)
    return UserResponse.model_validate(current_user)


# ─────────────────────────────────────────────────────────────────────────────
# Admin: tạo user
# ─────────────────────────────────────────────────────────────────────────────
@router.post("/users", response_model=UserResponse)
async def create_user(
    request: UserCreate,
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN)),
):
    """Tạo user mới (chỉ Admin)"""
    result = await db.execute(select(AppUser).where(AppUser.username == request.username))
    if result.scalar_one_or_none():
        raise HTTPException(status_code=400, detail="Username đã tồn tại")

    user = AppUser(
        username=request.username,
        password_hash=get_password_hash(request.password),
        full_name=request.full_name,
        role=request.role,
        employee_id=request.employee_id,
    )
    db.add(user)
    await db.flush()
    await log_audit(
        db, "app_users", user.id, "CREATE", current_user.username,
        after_data={"username": user.username, "role": user.role.value, "employee_id": user.employee_id},
        notes=f"Tạo tài khoản {user.username}"
    )
    await db.commit()
    await db.refresh(user)
    return UserResponse.model_validate(user)
