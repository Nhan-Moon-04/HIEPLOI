from contextlib import asynccontextmanager
import logging
from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy import text
from app.config import get_settings
from app.utils.rate_limiter import InMemoryRateLimiter
from app.utils.security import get_rate_limit_ip

from app.database import engine, Base
from app.models import *  # noqa: F401, F403 - Import all models so they register with Base (includes UserSession)
from app.routers import auth, shifts, employees, dashboard, holidays, schedules, overtime, attendance, import_export, meal_allowance, salaries, audit, leave, union
from app.routers import meal_approval as meal_approval_router
from app.routers import admin_users, password as password_router
from app.routers import department as department_router
from app.routers import chat as chat_router
from app.services.seed import seed_database

logger = logging.getLogger("hieploi.security")
_api_rate_limiter = InMemoryRateLimiter()
_AUTH_STRICT_PATHS = {
    "/api/auth/login",
    "/api/auth/otp/verify",
    "/api/auth/otp/resend",
    "/api/auth/forgot-password",
    "/api/auth/reset-password",
}
_MAX_REQUEST_BYTES = 55 * 1024 * 1024  # 55 MB envelope (for 50 MB backup restores)


async def run_migration():
    """Chạy migration thủ công — thêm cột nếu chưa tồn tại"""
    for stmt in [
        "ALTER TABLE employees ADD COLUMN IF NOT EXISTS dependents INTEGER DEFAULT 0",
        "ALTER TABLE advance_payments ADD COLUMN IF NOT EXISTS loan_id INTEGER",
        "ALTER TABLE advance_payments ADD COLUMN IF NOT EXISTS installment_no INTEGER DEFAULT 1",
        "ALTER TABLE app_users ADD COLUMN IF NOT EXISTS is_setup_completed BOOLEAN DEFAULT FALSE",
        "ALTER TABLE user_sessions ADD COLUMN IF NOT EXISTS device_id VARCHAR(100)",
        "ALTER TABLE otp_codes ADD COLUMN IF NOT EXISTS last_sent_at TIMESTAMP",
        "ALTER TABLE departments ADD COLUMN IF NOT EXISTS sort_order INTEGER DEFAULT 0",
        "ALTER TABLE employees ADD COLUMN IF NOT EXISTS sort_order INTEGER DEFAULT 9999",
        "ALTER TABLE company_holidays ADD COLUMN IF NOT EXISTS scope VARCHAR(32) DEFAULT 'all'",
        "ALTER TABLE company_holidays ADD COLUMN IF NOT EXISTS departments VARCHAR(512)",
        "ALTER TABLE company_holidays ADD COLUMN IF NOT EXISTS duration VARCHAR(16) DEFAULT 'full'",
    ]:
        try:
            async with engine.begin() as conn:
                await conn.execute(text(stmt))
        except Exception:
            pass

    # Tự động thêm mã ca sếp "SEP" vào database nếu chưa tồn tại
    try:
        from app.models.shift import ShiftTemplate
        from app.database import AsyncSessionLocal
        from sqlalchemy import select
        from datetime import time
        
        async with AsyncSessionLocal() as session:
            res = await session.execute(select(ShiftTemplate).where(ShiftTemplate.code == "SEP"))
            if not res.scalar_one_or_none():
                sep_shift = ShiftTemplate(
                    code="SEP",
                    name="Ca sếp (Tự động tiền ăn)",
                    start_time=time(8, 0),
                    end_time=time(17, 0),
                    break_minutes=60,
                    standard_hours=8,
                    default_overtime_hours=0,
                    meal_allowance=40000,
                    meal_count=2,
                    is_night_shift=False,
                    is_leave_code=False,
                    is_paid_leave=False
                )
                session.add(sep_shift)
                await session.commit()
                print("[OK] Seeded SEP shift template")
    except Exception as e:
        print(f"Error seeding SEP shift: {e}")


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Startup: create tables + seed data"""
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    await run_migration()
    # await seed_database()  # Dừng tự động seed dữ liệu theo yêu cầu
    yield
    await engine.dispose()


settings = get_settings()

# Production startup security warning (ref: XNK Program.cs)
if not settings.DEBUG:
    if len(settings.SECRET_KEY or "") < 32 or "change" in (settings.SECRET_KEY or "").lower():
        logger.critical(
            "SECURITY WARNING: SECRET_KEY yếu hoặc dùng giá trị mặc định trong môi trường Production! "
            "Hãy cấu hình SECRET_KEY (>= 32 ký tự ngẫu nhiên) trong tệp .env."
        )

app = FastAPI(
    title="Hiệp Lợi HR System",
    description="Hệ thống quản lý chấm công & lương - Cty TNHH Hiệp Lợi",
    version="1.0.0",
    lifespan=lifespan,
    # Chỉ bật Swagger UI / OpenAPI khi DEBUG=true (tương tự XNK)
    docs_url="/docs" if settings.DEBUG else None,
    redoc_url="/redoc" if settings.DEBUG else None,
    openapi_url="/openapi.json" if settings.DEBUG else None,
)

# ── 1. Security Headers + Body Limit + Global/Auth Rate Limit + Sanitized Exception Pipeline ──
@app.middleware("http")
async def security_hardening_middleware(request: Request, call_next):
    path = request.url.path

    # Global max Content-Length guard (HTTP 413)
    raw_len = request.headers.get("content-length")
    if raw_len and raw_len.isdigit() and int(raw_len) > _MAX_REQUEST_BYTES:
        return JSONResponse(
            status_code=413,
            content={"detail": "Dung lượng yêu cầu vượt quá giới hạn cho phép (55MB)."},
        )

    # Sliding-window rate limiting on /api/* (exempt /api/health & CORS preflight OPTIONS)
    if path.startswith("/api/") and path != "/api/health" and request.method != "OPTIONS":
        client_ip = get_rate_limit_ip(request)
        if path in _AUTH_STRICT_PATHS and request.method == "POST":
            allowed, _, retry_after = _api_rate_limiter.check(f"auth:{client_ip}", max_count=20, window_minutes=1)
            if not allowed:
                return JSONResponse(
                    status_code=429,
                    content={"detail": "Quá nhiều yêu cầu xác thực. Vui lòng thử lại sau 1 phút."},
                    headers={"Retry-After": str(max(1, retry_after))},
                )
            _api_rate_limiter.record(f"auth:{client_ip}")
        else:
            allowed, _, retry_after = _api_rate_limiter.check(f"api:{client_ip}", max_count=240, window_minutes=1)
            if not allowed:
                return JSONResponse(
                    status_code=429,
                    content={"detail": "Quá nhiều yêu cầu trong thời gian ngắn. Vui lòng chờ giây lát."},
                    headers={"Retry-After": str(max(1, retry_after))},
                )
            _api_rate_limiter.record(f"api:{client_ip}")

    try:
        response = await call_next(request)
    except Exception:
        logger.exception("Unhandled exception on %s %s", request.method, path)
        response = JSONResponse(
            status_code=500,
            content={"detail": "Đã xảy ra lỗi hệ thống. Vui lòng thử lại sau hoặc liên hệ Quản trị viên."},
        )

    # Hardened Security Headers (ref: XNK Program.cs)
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["X-Frame-Options"] = "DENY"
    response.headers["Referrer-Policy"] = "strict-origin-when-cross-origin"
    response.headers["Permissions-Policy"] = "camera=(), microphone=(), geolocation=(), payment=(), usb=()"
    response.headers["X-Permitted-Cross-Domain-Policies"] = "none"
    if not settings.DEBUG or request.url.scheme == "https" or request.headers.get("x-forwarded-proto") == "https":
        response.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"
    if path.startswith("/api/auth"):
        response.headers["Cache-Control"] = "no-store, no-cache, must-revalidate"
        response.headers["Pragma"] = "no-cache"

    return response


# CORS (mở rộng theo .env ALLOWED_ORIGINS, giữ đầy đủ localhost & FRONTEND_URL)
_cors_origins = [
    "http://localhost:5173",
    "http://localhost:3000",
    "http://127.0.0.1:5173",
    settings.FRONTEND_URL,
]
if settings.ALLOWED_ORIGINS:
    _cors_origins.extend([o.strip() for o in settings.ALLOWED_ORIGINS.split(",") if o.strip()])
_cors_origins = list(dict.fromkeys([o.rstrip("/") for o in _cors_origins if o]))

app.add_middleware(
    CORSMiddleware,
    allow_origins=_cors_origins,
    allow_credentials=True,
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type", "Accept", "X-Client-Public-IP", "X-Requested-With"],
    expose_headers=["Content-Disposition", "Retry-After", "X-Lockout-Seconds", "X-Attempts-Remaining"],
    max_age=43200,
)

# Register routers
app.include_router(auth.router, prefix="/api")
app.include_router(shifts.router, prefix="/api")
app.include_router(employees.router, prefix="/api")
app.include_router(dashboard.router, prefix="/api")
app.include_router(holidays.router, prefix="/api")
app.include_router(schedules.router, prefix="/api")
app.include_router(overtime.router, prefix="/api")
app.include_router(attendance.router, prefix="/api")
app.include_router(import_export.router, prefix="/api")
app.include_router(salaries.router, prefix="/api")
app.include_router(meal_allowance.router, prefix="/api")
app.include_router(audit.router, prefix="/api")
app.include_router(leave.router, prefix="/api")
app.include_router(union.router, prefix="/api")
app.include_router(admin_users.router, prefix="/api")
app.include_router(password_router.router, prefix="/api")
app.include_router(department_router.router, prefix="/api")
app.include_router(chat_router.router, prefix="/api")
app.include_router(meal_approval_router.router, prefix="/api")

# Serve chat uploaded files
from fastapi.staticfiles import StaticFiles
import os
_upload_dir = os.path.join(os.path.dirname(os.path.dirname(__file__)), "uploads", "chat")
os.makedirs(_upload_dir, exist_ok=True)


@app.get("/api/health")
async def health_check():
    return {"status": "ok", "app": "Hiệp Lợi HR System"}
