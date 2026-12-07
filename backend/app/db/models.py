# ============================================
# DueDay Backend - SQLAlchemy Veritabanı Modelleri
# ============================================
# Veritabanı tablolarının Python sınıfları olarak tanımı.
# Her model bir PostgreSQL tablosuna karşılık gelir.
# ============================================

import uuid
from datetime import datetime, date
from decimal import Decimal

from sqlalchemy import (
    Column,
    String,
    DateTime,
    Date,
    Integer,
    Numeric,
    Text,
    ForeignKey,
    Enum as SQLEnum,
    func,
    UniqueConstraint,
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship

from app.db.database import Base

import enum


# ============================================
# Enum Tanımları
# ============================================
class BillingCycle(str, enum.Enum):
    """
    Abonelik faturalandırma döngüsü.
    str'den türetilmesi JSON serileştirmeyi kolaylaştırır.
    """
    AYLIK = "aylik"
    YILLIK = "yillik"


# ============================================
# KULLANICI MODELİ (User)
# ============================================
class User(Base):
    """
    Kullanıcı tablosu.

    Gelecekteki yetkilendirme sistemi (JWT, OAuth vb.) için hazırlık.
    Şimdilik temel kullanıcı bilgilerini tutar.
    """
    __tablename__ = "users"

    # UUID v4 ile benzersiz kullanıcı kimliği
    # (ardışık ID yerine UUID kullanmak güvenlik açısından daha iyidir;
    #  tahmin edilebilir ID'ler IDOR saldırılarına yol açabilir)
    id = Column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        index=True,
        comment="Kullanıcının benzersiz tanımlayıcısı (UUID v4)",
    )

    # E-posta adresi - benzersiz ve zorunlu
    email = Column(
        String(320),  # RFC 5321 standardına göre max e-posta uzunluğu
        unique=True,
        nullable=False,
        index=True,
        comment="Kullanıcının e-posta adresi",
    )

    # Kullanıcı adı soyadı
    full_name = Column(
        String(255),
        nullable=False,
        comment="Kullanıcının tam adı",
    )

    # Hashlenmiş şifre (bcrypt) — düz metin şifre ASLA saklanmaz
    hashed_password = Column(
        String(1024),
        nullable=False,
        comment="Bcrypt ile hashlenmiş kullanıcı şifresi",
    )

    # Oluşturulma tarihi - sunucu tarafında otomatik atanır
    created_at = Column(
        DateTime(timezone=True),
        server_default=func.now(),
        nullable=False,
        comment="Hesabın oluşturulma zamanı (UTC)",
    )

    # ============================================
    # İlişkiler (Relationships)
    # ============================================
    # Kullanıcının sahip olduğu varlıklar
    # cascade="all, delete-orphan": Kullanıcı silindiğinde ilişkili
    # varlıklar da otomatik silinir (veri bütünlüğü)
    assets = relationship(
        "Asset",
        back_populates="owner",
        cascade="all, delete-orphan",
        lazy="selectin",  # N+1 sorgu problemini önler
    )

    # Kullanıcının abonelikleri
    subscriptions = relationship(
        "Subscription",
        back_populates="owner",
        cascade="all, delete-orphan",
        lazy="selectin",
    )

    def __repr__(self) -> str:
        return f"<User(id={self.id}, email={self.email})>"


# ============================================
# VARLIK MODELİ (Asset)
# ============================================
class Asset(Base):
    """
    Kullanıcının sahip olduğu fiziksel varlıklar tablosu.

    Elektronik cihazlar, ev aletleri vb. ürünlerin garanti ve
    satın alma bilgilerini tutar. Flutter'daki Isar veritabanı
    ile eşitlenecektir.
    """
    __tablename__ = "assets"
    __table_args__ = (
        UniqueConstraint("user_id", "item_name", name="uix_user_asset_name"),
    )

    # Benzersiz varlık kimliği
    id = Column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        index=True,
        comment="Varlığın benzersiz tanımlayıcısı (UUID v4)",
    )

    # Kullanıcı ile ilişki (Foreign Key)
    # ondelete="CASCADE": Kullanıcı silindiğinde varlıkları da sil
    user_id = Column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
        comment="Varlığın sahibi olan kullanıcının ID'si",
    )

    # Ürün adı (örn: "MacBook Pro 14", "Samsung TV 55")
    item_name = Column(
        String(255),
        nullable=False,
        comment="Ürünün adı veya modeli",
    )

    # Satıcı/Mağaza adı (örn: "Apple Store", "MediaMarkt")
    vendor_name = Column(
        String(255),
        nullable=True,
        comment="Ürünün satın alındığı mağaza veya satıcı",
    )

    # Satın alma tarihi
    purchase_date = Column(
        Date,
        nullable=True,
        comment="Ürünün satın alındığı tarih",
    )

    # Fiyat - Numeric tip ile kuruş hassasiyetinde saklama
    # (Float kullanmak finansal hesaplamalarda hatalara yol açar!)
    price = Column(
        Numeric(precision=12, scale=2),
        nullable=True,
        comment="Ürünün satın alma fiyatı (max 12 hane, 2 ondalık)",
    )

    # Garanti süresi (ay olarak)
    warranty_months = Column(
        Integer,
        nullable=True,
        comment="Garanti süresi (ay cinsinden)",
    )

    # Kullanıcı notları
    notes = Column(
        Text,
        nullable=True,
        comment="Ürün hakkında kullanıcının eklediği notlar",
    )

    # Oluşturulma tarihi
    created_at = Column(
        DateTime(timezone=True),
        server_default=func.now(),
        nullable=False,
        comment="Kaydın oluşturulma zamanı (UTC)",
    )

    # ============================================
    # İlişki: Varlık → Kullanıcı (Many-to-One)
    # ============================================
    owner = relationship("User", back_populates="assets")

    def __repr__(self) -> str:
        return f"<Asset(id={self.id}, item_name={self.item_name})>"


# ============================================
# ABONELİK MODELİ (Subscription)
# ============================================
class Subscription(Base):
    """
    Kullanıcının aktif abonelikleri tablosu.

    Netflix, Spotify, iCloud gibi dijital aboneliklerin takibini sağlar.
    Bir sonraki faturalandırma tarihini hesaplayarak kullanıcıya
    bildirim gönderilmesine zemin hazırlar.
    """
    __tablename__ = "subscriptions"
    __table_args__ = (
        UniqueConstraint("user_id", "name", name="uix_user_subscription_name"),
    )

    # Benzersiz abonelik kimliği
    id = Column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
        index=True,
        comment="Aboneliğin benzersiz tanımlayıcısı (UUID v4)",
    )

    # Kullanıcı ile ilişki
    user_id = Column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
        comment="Aboneliğin sahibi olan kullanıcının ID'si",
    )

    # Abonelik adı (örn: "Netflix Premium", "Spotify Family")
    name = Column(
        String(255),
        nullable=False,
        comment="Abonelik hizmetinin adı",
    )

    # Abonelik ücreti
    price = Column(
        Numeric(precision=12, scale=2),
        nullable=False,
        comment="Abonelik ücreti (max 12 hane, 2 ondalık)",
    )

    # Faturalandırma döngüsü (Aylık veya Yıllık)
    billing_cycle = Column(
        SQLEnum(BillingCycle, name="billing_cycle_enum", create_constraint=True),
        nullable=False,
        default=BillingCycle.AYLIK,
        comment="Faturalandırma periyodu: 'aylik' veya 'yillik'",
    )

    # Bir sonraki faturalandırma tarihi
    next_billing_date = Column(
        Date,
        nullable=False,
        comment="Bir sonraki ödeme tarihi",
    )

    # Oluşturulma tarihi
    created_at = Column(
        DateTime(timezone=True),
        server_default=func.now(),
        nullable=False,
        comment="Kaydın oluşturulma zamanı (UTC)",
    )

    # ============================================
    # İlişki: Abonelik → Kullanıcı (Many-to-One)
    # ============================================
    owner = relationship("User", back_populates="subscriptions")

    def __repr__(self) -> str:
        return f"<Subscription(id={self.id}, name={self.name})>"
