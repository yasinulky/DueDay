# ============================================
# DueDay Backend - Kimlik Dogrulama (Auth) Rotalari
# ============================================
# /api/v1/auth altindaki register ve login endpoint'lerini tanimlar.
# ============================================

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.security import OAuth2PasswordRequestForm
from sqlalchemy.orm import Session

from app.db.database import get_db
from app.schemas.schemas import UserCreate, UserResponse, Token
from app.crud import crud
from app.core.security import get_password_hash, verify_password, create_access_token

router = APIRouter()


@router.post(
    "/register",
    response_model=UserResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Yeni kullanici kaydi",
    description="E-posta, isim ve sifre ile yeni bir kullanici hesabi olusturur.",
)
def register(user_data: UserCreate, db: Session = Depends(get_db)):
    """
    Yeni kullanici kaydi (Register).

    Akis:
      1. E-posta adresinin daha once kullanilip kullanilmadigini kontrol et
      2. Sifreyi bcrypt ile hashle
      3. Kullaniciyi veritabanina kaydet
      4. UserResponse dondur (sifre hash'i DONMEZ)

    Args:
        user_data: Kullanici kayit bilgileri (full_name, email, password)
        db: Veritabani oturumu

    Raises:
        HTTPException 400: E-posta zaten kayitliysa
    """
    # E-posta benzersizlik kontrolu
    existing_user = crud.get_user_by_email(db, email=user_data.email)
    if existing_user:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Bu e-posta adresi zaten kayitli.",
        )

    # Sifreyi hashle ve kullaniciyi olustur
    hashed_password = get_password_hash(user_data.password)
    db_user = crud.create_user(
        db=db,
        user_data=user_data,
        hashed_password=hashed_password,
    )
    return db_user


@router.post(
    "/login",
    response_model=Token,
    summary="Kullanici girisi",
    description="E-posta ve sifre ile giris yapar, JWT access token dondurur.",
)
def login(
    form_data: OAuth2PasswordRequestForm = Depends(),
    db: Session = Depends(get_db),
):
    """
    Kullanici girisi (Login).

    OAuth2PasswordRequestForm kullanir:
      - username alani: e-posta adresi olarak kullanilir
      - password alani: kullanici sifresi

    Akis:
      1. E-posta ile kullaniciyi bul
      2. Sifreyi dogrula (bcrypt karsilastirma)
      3. JWT access token uret ve dondur

    NOT: OAuth2 standardi "username" alani kullanir. Flutter'dan
    istek atarken e-postanizi "username" alanina yazin.

    Args:
        form_data: OAuth2 login formu (username=email, password)
        db: Veritabani oturumu

    Raises:
        HTTPException 401: E-posta veya sifre yanlis
    """
    # Kullaniciyi e-posta ile bul
    user = crud.get_user_by_email(db, email=form_data.username)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="E-posta veya sifre hatali.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    # Sifreyi dogrula
    if not verify_password(form_data.password, user.hashed_password):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="E-posta veya sifre hatali.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    # JWT token uret — payload'a kullanici ID'sini koy
    access_token = create_access_token(data={"sub": str(user.id)})

    return Token(access_token=access_token, token_type="bearer")
