# ============================================
# DueDay Backend - Bagimlilik Enjeksiyonu (Dependencies)
# ============================================
# FastAPI'nin Depends() sistemi ile isteklerde
# kimlik dogrulamasi yapan yardimci fonksiyonlar.
# ============================================

from uuid import UUID

from fastapi import Depends, HTTPException, status
from fastapi.security import OAuth2PasswordBearer
from jose import JWTError, jwt
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.security import ALGORITHM
from app.db.database import get_db
from app.db.models import User

settings = get_settings()

# ============================================
# OAuth2 Sema Tanimlamasi
# ============================================
# tokenUrl: Swagger UI'daki "Authorize" butonunun login
# istegini gondereceği endpoint'i belirtir.
# Bu, Swagger UI'da otomatik bir login formu olusturur.
oauth2_scheme = OAuth2PasswordBearer(tokenUrl="/api/v1/auth/login")


def get_current_user(
    token: str = Depends(oauth2_scheme),
    db: Session = Depends(get_db),
) -> User:
    """
    HTTP Header'daki Bearer token'i dogrualar ve kullanici nesnesini dondurur.

    Akis:
      1. Authorization header'indan token'i al (OAuth2PasswordBearer yapar)
      2. Token'i decode et ve "sub" (subject) claim'ini oku
      3. sub icindeki user_id ile veritabanindan kullaniciyi bul
      4. Herhangi bir adimda hata olursa 401 Unauthorized dondur

    Kullanim (endpoint'lerde):
        @router.get("/my-data")
        def get_my_data(current_user: User = Depends(get_current_user)):
            # current_user artik dogrulanmis kullanici nesnesi
            ...

    Args:
        token: Bearer token (Header'dan otomatik alinir)
        db: Veritabani oturumu (DI ile saglanir)

    Returns:
        Dogrulanmis User nesnesi

    Raises:
        HTTPException 401: Token gecersiz, suresi dolmus veya kullanici bulunamadiysa
    """
    credentials_exception = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Kimlik dogrulanamadi. Gecersiz veya suresi dolmus token.",
        headers={"WWW-Authenticate": "Bearer"},
    )

    try:
        # Token'i decode et
        payload = jwt.decode(
            token,
            settings.SECRET_KEY,
            algorithms=[ALGORITHM],
        )
        # "sub" claim'i kullanicinin UUID'sini icerir
        user_id_str: str = payload.get("sub")
        if user_id_str is None:
            raise credentials_exception
    except JWTError:
        # Token gecersiz, suresi dolmus veya imza uyusmuyor
        raise credentials_exception

    # Kullaniciyi veritabanindan getir
    try:
        user_id = UUID(user_id_str)
    except ValueError:
        raise credentials_exception

    user = db.get(User, user_id)
    if user is None:
        raise credentials_exception

    return user
