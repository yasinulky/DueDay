# ============================================
# DueDay Backend - Guvenlik Katmani (Security)
# ============================================
# Sifre hashleme (bcrypt) ve JWT token uretimi/dogrulamasi.
# Tum kriptografik islemler bu modülde merkezlestirilir.
# ============================================

from datetime import datetime, timedelta, timezone
from typing import Optional

from jose import jwt
import bcrypt

from app.core.config import get_settings

settings = get_settings()

# ============================================
# Sifre Hashleme Yapilandirmasi
# ============================================
# Doğrudan bcrypt modülü kullanılmıştır (passlib yerine).

# JWT Ayarlari
ALGORITHM = "HS256"


def get_password_hash(password: str) -> str:
    """
    Düz metin şifreyi bcrypt ile hashler.

    Bcrypt her çağrıda rastgele bir salt üretir,
    bu yüzden aynı şifre farklı hash'ler verir (güvenlik için kritik).

    Args:
        password: Kullanıcının düz metin şifresi

    Returns:
        Bcrypt ile hashlenmiş şifre stringi
    """
    salt = bcrypt.gensalt()
    hashed = bcrypt.hashpw(password.encode('utf-8'), salt)
    return hashed.decode('utf-8')


def verify_password(plain_password: str, hashed_password: str) -> bool:
    """
    Düz metin şifreyi hashlenmiş şifre ile karşılaştırır.

    Timing-attack'lara karşı sabit zamanlı karşılaştırma yapar.

    Args:
        plain_password: Kullanıcının girdiği düz metin şifre
        hashed_password: Veritabanındaki hashlenmiş şifre

    Returns:
        True: Şifreler eşleşiyor, False: Eşleşmiyor
    """
    try:
        return bcrypt.checkpw(
            plain_password.encode('utf-8'),
            hashed_password.encode('utf-8')
        )
    except Exception:
        return False


def create_access_token(
    data: dict,
    expires_delta: Optional[timedelta] = None,
) -> str:
    """
    JWT access token üretir.

    Token payload'ı:
      - sub: Kullanıcının benzersiz tanımlayıcısı (user_id)
      - exp: Token'ın geçerlilik bitiş zamanı (UTC)

    Args:
        data: Token payload'ına eklenecek veriler (örn: {"sub": str(user_id)})
        expires_delta: Özel geçerlilik süresi (None ise .env'deki değer kullanılır)

    Returns:
        Kodlanmış JWT string
    """
    to_encode = data.copy()

    if expires_delta:
        expire = datetime.now(timezone.utc) + expires_delta
    else:
        expire = datetime.now(timezone.utc) + timedelta(
            minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES
        )

    to_encode.update({"exp": expire})
    encoded_jwt = jwt.encode(
        to_encode,
        settings.SECRET_KEY,
        algorithm=ALGORITHM,
    )
    return encoded_jwt
