# ============================================
# DueDay Backend - Abonelik (Subscription) API Rotalari
# ============================================
# /api/v1/subscriptions altindaki tum endpoint'leri tanimlar.
#
# TUM ENDPOINT'LER JWT TOKEN GEREKTIRIR.
# Kullanici kimligini token'dan alir (get_current_user).
# ============================================

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from app.db.database import get_db
from app.db.models import User
from app.schemas.schemas import (
    SubscriptionCreate,
    SubscriptionUpdate,
    SubscriptionResponse,
)
from app.crud import crud
from app.core.dependencies import get_current_user
from app.core.responses import UTF8JSONResponse

router = APIRouter()


@router.post(
    "/",
    response_model=SubscriptionResponse,
    summary="Yeni abonelik ekle veya mevcut olanı güncelle (UPSERT)",
    description=(
        "Oturum acmis kullaniciya ait yeni bir abonelik kaydi olusturur. "
        "Ayni isimde (name) bir abonelik zaten varsa, mevcut kaydi gunceller."
    ),
)
def create_subscription(
    sub_data: SubscriptionCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Abonelik olusturur veya gunceller (UPSERT).

    user_id artik JSON body'den ALINMAZ.
    Token'daki kullanici kimliginden otomatik belirlenir.

    Dondurulen HTTP durum kodu:
      - 201 Created: Yeni kayit olusturuldu
      - 200 OK:      Mevcut kayit guncellendi
    """
    subscription, was_updated = crud.create_subscription(
        db=db, sub_data=sub_data, user_id=current_user.id
    )
    response_data = SubscriptionResponse.model_validate(subscription)

    if was_updated:
        return UTF8JSONResponse(
            content=response_data.model_dump(mode="json"),
            status_code=status.HTTP_200_OK,
        )
    return UTF8JSONResponse(
        content=response_data.model_dump(mode="json"),
        status_code=status.HTTP_201_CREATED,
    )


@router.get(
    "/",
    response_model=list[SubscriptionResponse],
    summary="Aboneliklerimi listele",
    description="Oturum acmis kullanicinin tum aboneliklerini dondurur.",
)
def get_my_subscriptions(
    skip: int = Query(0, ge=0, description="Atlanacak kayit sayisi"),
    limit: int = Query(100, ge=1, le=500, description="Donduruecek max kayit"),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Oturum acmis kullanicinin aboneliklerini sayfalandirilmis sekilde getirir.

    Eski endpoint: GET /user/{user_id}
    Yeni endpoint: GET / (token'dan user_id alinir)
    """
    return crud.get_subscriptions_by_user(
        db=db, user_id=current_user.id, skip=skip, limit=limit
    )


@router.get(
    "/{subscription_id}",
    response_model=SubscriptionResponse,
    summary="Abonelik detaylarini getir",
    description="Belirtilen UUID'ye sahip aboneligin bilgilerini dondurur.",
)
def get_subscription(
    subscription_id: UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Belirli bir aboneligi UUID ile getirir.
    Yalnizca kendi aboneligini goruntuleyebilir (yetki kontrolu).
    """
    db_sub = crud.get_subscription_by_id(db=db, subscription_id=subscription_id)
    if not db_sub:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Abonelik bulunamadi.",
        )
    # Yetki kontrolu
    if db_sub.user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Bu aboneligi goruntuleme yetkiniz yok.",
        )
    return db_sub


@router.patch(
    "/{subscription_id}",
    response_model=SubscriptionResponse,
    summary="Aboneligi guncelle",
    description="Mevcut bir aboneligin belirtilen alanlarini gunceller (Partial Update).",
)
def update_subscription(
    subscription_id: UUID,
    sub_data: SubscriptionUpdate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Aboneligi kismi guncelleme ile gunceller.
    Yalnizca kendi aboneligini guncelleyebilir.
    """
    db_sub = crud.get_subscription_by_id(db=db, subscription_id=subscription_id)
    if not db_sub:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Guncellenecek abonelik bulunamadi.",
        )
    if db_sub.user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Bu aboneligi guncelleme yetkiniz yok.",
        )

    updated_sub = crud.update_subscription(
        db=db, subscription_id=subscription_id, sub_data=sub_data
    )
    return updated_sub


@router.delete(
    "/{subscription_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Aboneligi sil",
    description="Belirtilen UUID'ye sahip abonelik kaydini kalici olarak siler.",
)
def delete_subscription(
    subscription_id: UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Aboneligi kalici olarak siler.
    Yalnizca kendi aboneligini silebilir.
    """
    db_sub = crud.get_subscription_by_id(db=db, subscription_id=subscription_id)
    if not db_sub:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Silinecek abonelik bulunamadi.",
        )
    if db_sub.user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Bu aboneligi silme yetkiniz yok.",
        )

    crud.delete_subscription(db=db, subscription_id=subscription_id)
    return None
