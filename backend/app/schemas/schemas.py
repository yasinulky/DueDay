# ============================================
# DueDay Backend - Pydantic Veri Doğrulama Şemaları
# ============================================
# Flutter'dan gelen JSON verilerini doğrular (validation).
# API yanıtlarını filtreler ve biçimlendirir.
#
# İsimlendirme Kuralı:
#   - *Create  → Yeni kayıt oluştururken kullanılır (istek gövdesi)
#   - *Update  → Mevcut kaydı güncellerken kullanılır (kısmi güncelleme)
#   - *Response → API yanıtında döndürülür (id, created_at dahil)
# ============================================

from datetime import datetime, date
from decimal import Decimal, InvalidOperation
from uuid import UUID
from typing import Optional, Union

from pydantic import BaseModel, EmailStr, Field, ConfigDict, field_validator


# ============================================
# JWT TOKEN ŞEMASI
# ============================================
class Token(BaseModel):
    """
    Login yanıtı olarak döndürülen JWT token şeması.

    Flutter uygulaması bu token'ı her istek Header'ına
    'Authorization: Bearer <access_token>' olarak ekleyecek.
    """
    access_token: str = Field(
        ...,
        description="JWT access token",
    )
    token_type: str = Field(
        default="bearer",
        description="Token tipi (her zaman 'bearer')",
    )


# ============================================
# KULLANICI ŞEMALarı (User)
# ============================================
class UserCreate(BaseModel):
    """
    Yeni kullanıcı kaydı oluştururken Flutter'dan beklenen veri yapısı.

    Register endpoint'i bu şemayı kullanır.
    Şifre düz metin olarak gelir, backend hashleyerek saklar.
    """
    full_name: str = Field(
        ...,
        min_length=1,
        max_length=255,
        description="Kullanıcının tam adı",
        examples=["Yasin Ulku"],
    )
    email: EmailStr = Field(
        ...,
        description="Kullanıcının geçerli e-posta adresi",
        examples=["kullanici@dueday.app"],
    )
    password: str = Field(
        ...,
        min_length=6,
        max_length=128,
        description="Kullanıcı şifresi (min 6, max 128 karakter)",
        examples=["guclu_sifre_123"],
    )


class UserResponse(BaseModel):
    """
    Kullanıcı bilgilerini döndürürken kullanılan şema.
    Hassas bilgiler (şifre, hash) burada YER ALMAZ.
    """
    id: UUID = Field(
        ...,
        description="Kullanıcının benzersiz tanımlayıcısı",
    )
    full_name: str = Field(
        ...,
        description="Kullanıcının tam adı",
    )
    email: EmailStr = Field(
        ...,
        description="Kullanıcının e-posta adresi",
    )
    created_at: datetime = Field(
        ...,
        description="Hesabın oluşturulma zamanı",
    )

    # SQLAlchemy modelinden otomatik dönüşüm için
    model_config = ConfigDict(from_attributes=True)


# ============================================
# VARLIK ŞEMALarı (Asset)
# ============================================
class AssetCreate(BaseModel):
    """
    Yeni varlık oluştururken Flutter'dan beklenen veri yapısı.

    NOT: user_id artık bu şemada YOK.
    Token'dan otomatik olarak alınır (get_current_user dependency).

    Zorunlu alanlar: item_name
    Opsiyonel alanlar: vendor_name, purchase_date, price,
                       warranty_months, notes

    Flutter (Dio) tarih alanlarını ISO string olarak gönderir;
    field_validator ile hem date hem str kabul edilir.
    """
    item_name: str = Field(
        ...,
        min_length=1,
        max_length=255,
        description="Ürünün adı veya modeli",
        examples=["MacBook Pro 14"],
    )
    vendor_name: Optional[str] = Field(
        default=None,
        max_length=255,
        description="Satıcı veya mağaza adı",
        examples=["Apple Store"],
    )
    purchase_date: Optional[date] = Field(
        default=None,
        description="Satın alma tarihi (YYYY-MM-DD veya ISO string)",
        examples=["2025-06-15"],
    )
    price: Optional[Decimal] = Field(
        default=None,
        ge=0,
        max_digits=12,
        decimal_places=2,
        description="Satın alma fiyatı (negatif olamaz)",
        examples=[74999.99],
    )
    warranty_months: Optional[int] = Field(
        default=None,
        ge=0,
        le=600,  # Maksimum 50 yıl garanti (mantıksal sınır)
        description="Garanti süresi (ay cinsinden, 0-600 arası)",
        examples=[24],
    )
    notes: Optional[str] = Field(
        default=None,
        max_length=2000,
        description="Ürün hakkında notlar (max 2000 karakter)",
        examples=["Space Gray, 16GB RAM, 512GB SSD"],
    )

    @field_validator("purchase_date", mode="before")
    @classmethod
    def parse_purchase_date(cls, v):
        """Flutter'dan string olarak gelen tarihi date nesnesine dönüştürür."""
        if v is None or v == "":
            return None
        if isinstance(v, date):
            return v
        if isinstance(v, str):
            try:
                return date.fromisoformat(v)
            except ValueError:
                raise ValueError(f"Geçersiz tarih formatı: '{v}'. Beklenen: YYYY-MM-DD")
        return v

    @field_validator("price", mode="before")
    @classmethod
    def parse_price(cls, v):
        """Float, int veya string olarak gelen fiyatı Decimal'e dönüştürür."""
        if v is None:
            return None
        if isinstance(v, Decimal):
            return v
        try:
            return Decimal(str(v))
        except (InvalidOperation, ValueError):
            raise ValueError(f"Geçersiz fiyat değeri: '{v}'")


class AssetUpdate(BaseModel):
    """
    Mevcut varlığı güncellerken kullanılan şema.

    Tüm alanlar opsiyonel: Yalnızca gönderilen alanlar güncellenir
    (Partial Update / PATCH semantiği).
    """
    item_name: Optional[str] = Field(
        None,
        min_length=1,
        max_length=255,
        description="Ürünün yeni adı",
    )
    vendor_name: Optional[str] = Field(
        None,
        max_length=255,
        description="Yeni satıcı adı",
    )
    purchase_date: Optional[date] = Field(
        None,
        description="Yeni satın alma tarihi",
    )
    price: Optional[Decimal] = Field(
        None,
        ge=0,
        max_digits=12,
        decimal_places=2,
        description="Yeni fiyat",
    )
    warranty_months: Optional[int] = Field(
        None,
        ge=0,
        le=600,
        description="Yeni garanti süresi (ay)",
    )
    notes: Optional[str] = Field(
        None,
        max_length=2000,
        description="Yeni notlar",
    )


class AssetResponse(BaseModel):
    """
    Varlık bilgilerini döndürürken kullanılan şema.
    Veritabanından gelen SQLAlchemy modelini JSON'a dönüştürür.
    """
    id: UUID = Field(..., description="Varlığın benzersiz ID'si")
    user_id: UUID = Field(..., description="Sahibinin kullanıcı ID'si")
    item_name: str = Field(..., description="Ürün adı")
    vendor_name: Optional[str] = Field(None, description="Satıcı adı")
    purchase_date: Optional[date] = Field(None, description="Satın alma tarihi")
    price: Optional[Decimal] = Field(None, description="Fiyat")
    warranty_months: Optional[int] = Field(None, description="Garanti süresi (ay)")
    notes: Optional[str] = Field(None, description="Notlar")
    created_at: datetime = Field(..., description="Oluşturulma zamanı")

    model_config = ConfigDict(from_attributes=True)


# ============================================
# ABONELİK ŞEMALarı (Subscription)
# ============================================
class SubscriptionCreate(BaseModel):
    """
    Yeni abonelik oluştururken Flutter'dan beklenen veri yapısı.

    NOT: user_id artık bu şemada YOK.
    Token'dan otomatik olarak alınır (get_current_user dependency).

    Flutter (Dio) tarih ve fiyat alanlarını farklı tiplerde
    gönderebilir; field_validator ile esnek kabul sağlanır.
    """
    name: str = Field(
        ...,
        min_length=1,
        max_length=255,
        description="Abonelik hizmetinin adı",
        examples=["Netflix Premium"],
    )
    price: Decimal = Field(
        ...,
        ge=0,
        max_digits=12,
        decimal_places=2,
        description="Abonelik ücreti (negatif olamaz)",
        examples=[249.99],
    )
    billing_cycle: str = Field(
        ...,
        description="Faturalandırma döngüsü: 'aylik' veya 'yillik'",
        examples=["aylik"],
    )
    next_billing_date: date = Field(
        ...,
        description="Bir sonraki ödeme tarihi (YYYY-MM-DD veya ISO string)",
        examples=["2025-08-01"],
    )

    @field_validator("next_billing_date", mode="before")
    @classmethod
    def parse_next_billing_date(cls, v):
        """Flutter'dan string olarak gelen tarihi date nesnesine dönüştürür."""
        if v is None or v == "":
            raise ValueError("next_billing_date boş olamaz.")
        if isinstance(v, date):
            return v
        if isinstance(v, str):
            try:
                return date.fromisoformat(v)
            except ValueError:
                raise ValueError(f"Geçersiz tarih formatı: '{v}'. Beklenen: YYYY-MM-DD")
        return v

    @field_validator("price", mode="before")
    @classmethod
    def parse_price(cls, v):
        """Float, int veya string olarak gelen fiyatı Decimal'e dönüştürür."""
        if v is None:
            raise ValueError("price boş olamaz.")
        if isinstance(v, Decimal):
            return v
        try:
            return Decimal(str(v))
        except (InvalidOperation, ValueError):
            raise ValueError(f"Geçersiz fiyat değeri: '{v}'")


class SubscriptionUpdate(BaseModel):
    """
    Mevcut aboneliği güncellerken kullanılan şema (Partial Update).
    """
    name: Optional[str] = Field(
        None,
        min_length=1,
        max_length=255,
        description="Yeni abonelik adı",
    )
    price: Optional[Decimal] = Field(
        None,
        ge=0,
        max_digits=12,
        decimal_places=2,
        description="Yeni ücret",
    )
    billing_cycle: Optional[str] = Field(
        None,
        description="Yeni faturalandırma döngüsü",
    )
    next_billing_date: Optional[date] = Field(
        None,
        description="Yeni ödeme tarihi",
    )


class SubscriptionResponse(BaseModel):
    """
    Abonelik bilgilerini döndürürken kullanılan şema.
    """
    id: UUID = Field(..., description="Aboneliğin benzersiz ID'si")
    user_id: UUID = Field(..., description="Sahibinin kullanıcı ID'si")
    name: str = Field(..., description="Abonelik adı")
    price: Decimal = Field(..., description="Ücret")
    billing_cycle: str = Field(..., description="Faturalandırma döngüsü")
    next_billing_date: date = Field(..., description="Sonraki ödeme tarihi")
    created_at: datetime = Field(..., description="Oluşturulma zamanı")

    model_config = ConfigDict(from_attributes=True)
