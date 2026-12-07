# ============================================
# DueDay Backend - Veritabanı CRUD İşlemleri
# ============================================
# Create, Read, Update, Delete işlemlerini
# SQLAlchemy ile gerçekleştirir.
# İş mantığı burada tutulur (Clean Architecture - Repository katmanı).
# ============================================

from uuid import UUID
from typing import Optional

from sqlalchemy.orm import Session
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError

from app.db.models import User, Asset, Subscription
from app.schemas.schemas import (
    UserCreate,
    AssetCreate,
    AssetUpdate,
    SubscriptionCreate,
    SubscriptionUpdate,
)


# ============================================
# KULLANICI (User) CRUD İŞLEMLERİ
# ============================================

def create_user(
    db: Session,
    user_data: UserCreate,
    hashed_password: str,
) -> User:
    """
    Yeni kullanıcı oluşturur.

    Şifre hashleme işlemi bu katmanda YAPILMAZ;
    router/service katmanından hashlenmiş şifre alınır
    (Separation of Concerns).

    Args:
        db: Veritabanı oturumu
        user_data: Kullanıcı kayıt bilgileri (email, full_name)
        hashed_password: Bcrypt ile hashlenmiş şifre
    """
    db_user = User(
        email=user_data.email,
        full_name=user_data.full_name,
        hashed_password=hashed_password,
    )
    db.add(db_user)
    db.commit()
    db.refresh(db_user)  # Veritabanından güncel veriyi al (id, created_at)
    return db_user


def get_user_by_id(db: Session, user_id: UUID) -> Optional[User]:
    """Kullanıcıyı UUID ile getirir."""
    return db.get(User, user_id)


def get_user_by_email(db: Session, email: str) -> Optional[User]:
    """Kullanıcıyı e-posta adresi ile getirir."""
    stmt = select(User).where(User.email == email)
    return db.execute(stmt).scalar_one_or_none()


def get_all_users(db: Session, skip: int = 0, limit: int = 100) -> list[User]:
    """
    Tüm kullanıcıları sayfalandırılmış şekilde getirir.

    Args:
        skip:  Atlanacak kayıt sayısı (offset)
        limit: Döndürülecek maksimum kayıt sayısı
    """
    stmt = select(User).offset(skip).limit(limit)
    return list(db.execute(stmt).scalars().all())


def delete_user(db: Session, user_id: UUID) -> bool:
    """
    Kullanıcıyı ve ilişkili tüm verileri siler.
    Cascade ayarı sayesinde asset'ler ve subscription'lar da silinir.
    Başarılıysa True, kullanıcı bulunamazsa False döndürür.
    """
    db_user = db.get(User, user_id)
    if not db_user:
        return False
    db.delete(db_user)
    db.commit()
    return True


# ============================================
# VARLIK (Asset) CRUD İŞLEMLERİ
# ============================================

def create_asset(db: Session, asset_data: AssetCreate, user_id: UUID) -> Asset:
    """
    Varlık (asset) kaydı oluşturur veya günceller (UPSERT).

    Önce veritabanında aynı (user_id, item_name) kombinasyonuna sahip
    bir kayıt olup olmadığını kontrol eder:
      - Kayıt VARSA  → Mevcut kaydın alanlarını günceller (Update).
      - Kayıt YOKSA   → Yepyeni bir kayıt oluşturur (Insert).

    IntegrityError catch'i, eşzamanlı isteklerde (race condition)
    oluşabilecek çift kayıtlara karşı son güvenlik katmanıdır.

    Args:
        db: Veritabanı oturumu
        asset_data: Varlık bilgileri (item_name, vendor_name, vb.)
        user_id: Token'dan alınan kullanıcı ID'si

    Returns:
        Asset: Oluşturulan veya güncellenen varlık kaydı
        bool: True ise güncelleme yapıldı, False ise yeni kayıt oluşturuldu
              (tuple olarak döndürülür)
    """
    # ── 1. Aynı (user_id, item_name) var mı kontrol et ──
    stmt = select(Asset).where(
        Asset.user_id == user_id,
        Asset.item_name == asset_data.item_name,
    )
    existing_asset = db.execute(stmt).scalar_one_or_none()

    if existing_asset:
        # ── KAYIT VAR → Güncelle (Update) ──
        update_data = asset_data.model_dump(exclude_unset=True)
        for field, value in update_data.items():
            setattr(existing_asset, field, value)

        db.commit()
        db.refresh(existing_asset)
        return existing_asset, True  # (asset, was_updated)

    # ── 2. KAYIT YOK → Yeni kayıt oluştur (Insert) ──
    db_asset = Asset(
        user_id=user_id,
        **asset_data.model_dump(),
    )
    db.add(db_asset)

    try:
        db.commit()
        db.refresh(db_asset)
        return db_asset, False  # (asset, was_updated)
    except IntegrityError:
        # Race condition güvenlik katmanı:
        # Eşzamanlı istek aynı anda insert denediyse,
        # biri hata alır ve mevcut kaydı günceller.
        db.rollback()
        existing_asset = db.execute(stmt).scalar_one()

        update_data = asset_data.model_dump(exclude_unset=True)
        for field, value in update_data.items():
            setattr(existing_asset, field, value)

        db.commit()
        db.refresh(existing_asset)
        return existing_asset, True  # (asset, was_updated)


def get_asset_by_id(db: Session, asset_id: UUID) -> Optional[Asset]:
    """Varlığı UUID ile getirir."""
    return db.get(Asset, asset_id)


def get_assets_by_user(
    db: Session,
    user_id: UUID,
    skip: int = 0,
    limit: int = 100,
) -> list[Asset]:
    """Belirli bir kullanıcının tüm varlıklarını sayfalandırılmış şekilde getirir."""
    stmt = (
        select(Asset)
        .where(Asset.user_id == user_id)
        .offset(skip)
        .limit(limit)
        .order_by(Asset.created_at.desc())  # En yeni kayıt en üstte
    )
    return list(db.execute(stmt).scalars().all())


def update_asset(
    db: Session,
    asset_id: UUID,
    asset_data: AssetUpdate,
) -> Optional[Asset]:
    """
    Mevcut bir varlığı günceller (Partial Update).
    Yalnızca gönderilen (None olmayan) alanlar güncellenir.
    """
    db_asset = db.get(Asset, asset_id)
    if not db_asset:
        return None

    # exclude_unset=True: Yalnızca istemcinin açıkça gönderdiği alanları al
    update_data = asset_data.model_dump(exclude_unset=True)
    for field, value in update_data.items():
        setattr(db_asset, field, value)

    db.commit()
    db.refresh(db_asset)
    return db_asset


def delete_asset(db: Session, asset_id: UUID) -> bool:
    """Varlığı siler. Başarılıysa True, bulunamazsa False döndürür."""
    db_asset = db.get(Asset, asset_id)
    if not db_asset:
        return False
    db.delete(db_asset)
    db.commit()
    return True


# ============================================
# ABONELİK (Subscription) CRUD İŞLEMLERİ
# ============================================

def create_subscription(
    db: Session,
    sub_data: SubscriptionCreate,
    user_id: UUID,
) -> Subscription:
    """
    Abonelik kaydı oluşturur veya günceller (UPSERT).

    Önce veritabanında aynı (user_id, name) kombinasyonuna sahip
    bir kayıt olup olmadığını kontrol eder:
      - Kayıt VARSA  → Mevcut kaydın alanlarını günceller (Update).
      - Kayıt YOKSA   → Yepyeni bir kayıt oluşturur (Insert).

    Args:
        db: Veritabanı oturumu
        sub_data: Abonelik bilgileri (name, price, billing_cycle, vb.)
        user_id: Token'dan alınan kullanıcı ID'si

    Returns:
        Subscription: Oluşturulan veya güncellenen abonelik kaydı
        bool: True ise güncelleme yapıldı, False ise yeni kayıt oluşturuldu
              (tuple olarak döndürülür)
    """
    # ── 1. Aynı (user_id, name) var mı kontrol et ──
    stmt = select(Subscription).where(
        Subscription.user_id == user_id,
        Subscription.name == sub_data.name,
    )
    existing_sub = db.execute(stmt).scalar_one_or_none()

    if existing_sub:
        # ── KAYIT VAR → Güncelle (Update) ──
        update_data = sub_data.model_dump(exclude_unset=True)
        for field, value in update_data.items():
            setattr(existing_sub, field, value)

        db.commit()
        db.refresh(existing_sub)
        return existing_sub, True  # (subscription, was_updated)

    # ── 2. KAYIT YOK → Yeni kayıt oluştur (Insert) ──
    db_subscription = Subscription(
        user_id=user_id,
        **sub_data.model_dump(),
    )
    db.add(db_subscription)

    try:
        db.commit()
        db.refresh(db_subscription)
        return db_subscription, False  # (subscription, was_updated)
    except IntegrityError:
        # Race condition güvenlik katmanı
        db.rollback()
        existing_sub = db.execute(stmt).scalar_one()

        update_data = sub_data.model_dump(exclude_unset=True)
        for field, value in update_data.items():
            setattr(existing_sub, field, value)

        db.commit()
        db.refresh(existing_sub)
        return existing_sub, True  # (subscription, was_updated)


def get_subscription_by_id(
    db: Session,
    subscription_id: UUID,
) -> Optional[Subscription]:
    """Aboneliği UUID ile getirir."""
    return db.get(Subscription, subscription_id)


def get_subscriptions_by_user(
    db: Session,
    user_id: UUID,
    skip: int = 0,
    limit: int = 100,
) -> list[Subscription]:
    """Belirli bir kullanıcının tüm aboneliklerini getirir."""
    stmt = (
        select(Subscription)
        .where(Subscription.user_id == user_id)
        .offset(skip)
        .limit(limit)
        .order_by(Subscription.next_billing_date.asc())  # Yaklaşan ödemeler önce
    )
    return list(db.execute(stmt).scalars().all())


def update_subscription(
    db: Session,
    subscription_id: UUID,
    sub_data: SubscriptionUpdate,
) -> Optional[Subscription]:
    """Mevcut bir aboneliği günceller (Partial Update)."""
    db_subscription = db.get(Subscription, subscription_id)
    if not db_subscription:
        return None

    update_data = sub_data.model_dump(exclude_unset=True)
    for field, value in update_data.items():
        setattr(db_subscription, field, value)

    db.commit()
    db.refresh(db_subscription)
    return db_subscription


def delete_subscription(db: Session, subscription_id: UUID) -> bool:
    """Aboneliği siler. Başarılıysa True, bulunamazsa False döndürür."""
    db_subscription = db.get(Subscription, subscription_id)
    if not db_subscription:
        return False
    db.delete(db_subscription)
    db.commit()
    return True
