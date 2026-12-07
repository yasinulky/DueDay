# ============================================
# DueDay Backend - Kullanıcı API Rotaları
# ============================================
# /api/v1/users altındaki tüm endpoint'leri tanımlar.
# ============================================

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.db.database import get_db
from app.db.models import User
from app.schemas.schemas import UserCreate, UserResponse
from app.crud import crud
from app.core.dependencies import get_current_user

# Router tanımı - prefix ve tag'ler main.py'de atanır
router = APIRouter()


# ============================================
# Mevcut Kullanıcı Bilgileri (Token-tabanlı)
# ============================================
@router.get(
    "/me",
    response_model=UserResponse,
    summary="Mevcut kullanıcı bilgilerini getir",
    description=(
        "JWT token'ı doğrulayarak giriş yapmış kullanıcının "
        "profil bilgilerini (id, full_name, email, created_at) döndürür. "
        "Şifre hash'i kesinlikle yanıta dahil edilmez."
    ),
)
def get_current_user_info(
    current_user: User = Depends(get_current_user),
):
    """
    Giriş yapmış kullanıcının kendi profil bilgilerini döndürür.

    Token doğrulanırsa veritabanından kullanıcı bilgileri çekilir
    ve UserResponse şeması ile filtrelenerek döndürülür.
    Hassas bilgiler (hashed_password) kesinlikle sızdırılmaz.
    """
    return current_user


# ============================================
# Hesap Silme (Kendi Hesabını Sil)
# ============================================
@router.delete(
    "/me",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Kendi hesabını sil",
    description=(
        "JWT token'ı doğrulayarak giriş yapmış kullanıcının kendi hesabını "
        "ve ona ait tüm verileri (varlıklar, abonelikler) kalıcı olarak siler. "
        "Bu işlem geri alınamaz."
    ),
)
def delete_own_account(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Giriş yapmış kullanıcının kendi hesabını siler.

    Model'deki cascade="all, delete-orphan" ve ondelete="CASCADE"
    ayarları sayesinde kullanıcıya ait tüm asset ve subscription
    kayıtları da otomatik olarak silinir.

    Başarılıysa 204 No Content döndürür.
    """
    crud.delete_user(db=db, user_id=current_user.id)
    return None


@router.post(
    "/",
    response_model=UserResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Yeni kullanıcı oluştur",
    description="Benzersiz e-posta adresi ile yeni bir kullanıcı kaydı oluşturur.",
)
def create_user(user_data: UserCreate, db: Session = Depends(get_db)):
    """
    Yeni kullanıcı oluşturur.
    E-posta zaten kayıtlıysa 400 hatası döndürür.
    """
    # E-posta adresinin daha önce kullanılıp kullanılmadığını kontrol et
    existing_user = crud.get_user_by_email(db, email=user_data.email)
    if existing_user:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Bu e-posta adresi zaten kayıtlı.",
        )
    return crud.create_user(db=db, user_data=user_data)


@router.get(
    "/",
    response_model=list[UserResponse],
    summary="Tüm kullanıcıları listele",
    description="Kayıtlı tüm kullanıcıları sayfalandırılmış şekilde döndürür.",
)
def get_users(
    skip: int = 0,
    limit: int = 100,
    db: Session = Depends(get_db),
):
    """Tüm kullanıcıları getirir (sayfalandırma destekli)."""
    return crud.get_all_users(db=db, skip=skip, limit=limit)


@router.get(
    "/{user_id}",
    response_model=UserResponse,
    summary="Kullanıcı detaylarını getir",
    description="Belirtilen UUID'ye sahip kullanıcının bilgilerini döndürür.",
)
def get_user(user_id: UUID, db: Session = Depends(get_db)):
    """Belirli bir kullanıcıyı UUID ile getirir."""
    db_user = crud.get_user_by_id(db=db, user_id=user_id)
    if not db_user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Kullanıcı bulunamadı.",
        )
    return db_user


@router.delete(
    "/{user_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Kullanıcıyı sil",
    description="Kullanıcıyı ve ilişkili tüm verilerini (varlıklar, abonelikler) siler.",
)
def delete_user(user_id: UUID, db: Session = Depends(get_db)):
    """
    Kullanıcıyı ve cascade ile ilişkili tüm kayıtları siler.
    Kullanıcı bulunamazsa 404 döndürür.
    """
    success = crud.delete_user(db=db, user_id=user_id)
    if not success:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Kullanıcı bulunamadı.",
        )
    return None
