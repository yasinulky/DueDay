# ============================================
# DueDay Backend - Varlik (Asset) API Rotalari
# ============================================
# /api/v1/assets altindaki tum endpoint'leri tanimlar.
#
# TUM ENDPOINT'LER JWT TOKEN GEREKTIRIR.
# Kullanici kimligini token'dan alir (get_current_user).
# ============================================

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from app.db.database import get_db
from app.db.models import User
from app.schemas.schemas import AssetCreate, AssetUpdate, AssetResponse
from app.crud import crud
from app.core.dependencies import get_current_user
from app.core.responses import UTF8JSONResponse

router = APIRouter()


@router.post(
    "/",
    response_model=AssetResponse,
    summary="Yeni varlik ekle veya mevcut olanı güncelle (UPSERT)",
    description=(
        "Oturum acmis kullaniciya ait yeni bir urun/varlik kaydi olusturur. "
        "Ayni isimde (item_name) bir varlik zaten varsa, mevcut kaydi gunceller."
    ),
)
def create_asset(
    asset_data: AssetCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Varlik olusturur veya gunceller (UPSERT).

    user_id artik JSON body'den ALINMAZ.
    Token'daki kullanici kimliginden otomatik belirlenir.

    Dondurulen HTTP durum kodu:
      - 201 Created: Yeni kayit olusturuldu
      - 200 OK:      Mevcut kayit guncellendi
    """
    asset, was_updated = crud.create_asset(
        db=db, asset_data=asset_data, user_id=current_user.id
    )
    response_data = AssetResponse.model_validate(asset)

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
    response_model=list[AssetResponse],
    summary="Varliklarimi listele",
    description="Oturum acmis kullanicinin tum varliklarini dondurur.",
)
def get_my_assets(
    skip: int = Query(0, ge=0, description="Atlanacak kayit sayisi"),
    limit: int = Query(100, ge=1, le=500, description="Donduruecek max kayit"),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Oturum acmis kullanicinin varliklarini sayfalandirilmis sekilde getirir.

    Eski endpoint: GET /user/{user_id}
    Yeni endpoint: GET / (token'dan user_id alinir)
    """
    return crud.get_assets_by_user(
        db=db, user_id=current_user.id, skip=skip, limit=limit
    )


@router.get(
    "/{asset_id}",
    response_model=AssetResponse,
    summary="Varlik detaylarini getir",
    description="Belirtilen UUID'ye sahip varligin bilgilerini dondurur.",
)
def get_asset(
    asset_id: UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Belirli bir varligi UUID ile getirir.
    Yalnizca kendi varligini goruntuleyebilir (yetki kontrolu).
    """
    db_asset = crud.get_asset_by_id(db=db, asset_id=asset_id)
    if not db_asset:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Varlik bulunamadi.",
        )
    # Yetki kontrolu: Baska kullanicinin varligina erisim engellenir
    if db_asset.user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Bu varligi goruntuleme yetkiniz yok.",
        )
    return db_asset


@router.patch(
    "/{asset_id}",
    response_model=AssetResponse,
    summary="Varligi guncelle",
    description="Mevcut bir varligin belirtilen alanlarini gunceller (Partial Update).",
)
def update_asset(
    asset_id: UUID,
    asset_data: AssetUpdate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Varligi kismi guncelleme (PATCH) ile gunceller.
    Yalnizca gonderilen alanlar degisir, digerleri korunur.
    Yalnizca kendi varligini guncelleyebilir.
    """
    # Oncelikle varligin varligini ve sahipligini dogrula
    db_asset = crud.get_asset_by_id(db=db, asset_id=asset_id)
    if not db_asset:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Guncellenecek varlik bulunamadi.",
        )
    if db_asset.user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Bu varligi guncelleme yetkiniz yok.",
        )

    updated_asset = crud.update_asset(db=db, asset_id=asset_id, asset_data=asset_data)
    return updated_asset


@router.delete(
    "/{asset_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Varligi sil",
    description="Belirtilen UUID'ye sahip varlik kaydini kalici olarak siler.",
)
def delete_asset(
    asset_id: UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Varligi kalici olarak siler.
    Yalnizca kendi varligini silebilir.
    """
    db_asset = crud.get_asset_by_id(db=db, asset_id=asset_id)
    if not db_asset:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Silinecek varlik bulunamadi.",
        )
    if db_asset.user_id != current_user.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Bu varligi silme yetkiniz yok.",
        )

    crud.delete_asset(db=db, asset_id=asset_id)
    return None
