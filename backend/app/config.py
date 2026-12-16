from pydantic_settings import BaseSettings
from functools import lru_cache


class Settings(BaseSettings):
    # Database
    DATABASE_URL: str = "postgresql+asyncpg://hieploi:hieploi2026@localhost:5432/hieploi_hr"
    DATABASE_URL_SYNC: str = "postgresql://hieploi:hieploi2026@localhost:5432/hieploi_hr"

    # JWT (Luôn nạp từ .env trong production — KHÔNG hardcode secret thực trong mã nguồn)
    SECRET_KEY: str = "dev-only-change-secret-key-in-env-min-32-chars"
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 43200   # 30 ngày (giữ tương thích cấu hình hiện tại)
    REFRESH_TOKEN_EXPIRE_DAYS: int = 30

    # App
    APP_NAME: str = "Hiệp Lợi HR System"
    DEBUG: bool = True
    FRONTEND_URL: str = "https://hieploivn.duckdns.org:444"       # URL frontend để tạo reset link (mặc định VPS)
    ALLOWED_ORIGINS: str = "https://hieploivn.duckdns.org:444,http://localhost:5173"  # Danh sách CORS origins bổ sung (phân tách bằng dấu phẩy)

    # SMTP Email (Gmail) — nạp từ .env
    SMTP_HOST: str = "smtp.gmail.com"
    SMTP_PORT: int = 587
    SMTP_USER: str = ""
    SMTP_PASSWORD: str = ""
    EMAIL_FROM_NAME: str = "Hiệp Lợi HR"

    # Security — Login lockout
    MAX_LOGIN_ATTEMPTS: int = 5
    LOCKOUT_MINUTES: int = 15

    # Security — Password reset
    RESET_TOKEN_EXPIRE_MINUTES: int = 5

    # Security — OTP
    OTP_EXPIRE_MINUTES: int = 5
    OTP_MAX_ATTEMPTS: int = 3

    # Security — Email rate limit (forgot password)
    EMAIL_RATE_LIMIT_MAX: int = 5
    EMAIL_RATE_LIMIT_WINDOW_MINUTES: int = 15

    class Config:
        import os
        env_file = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../.env")
        env_file_encoding = "utf-8"



@lru_cache()
def get_settings():
    return Settings()
