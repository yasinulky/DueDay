# ============================================
# DueDay Backend - Yapılandırma Yönetimi
# ============================================
# Ortam değişkenlerini merkezi bir noktadan yönetir.
# Pydantic Settings ile tip güvenliği sağlanır.
# ============================================

from pydantic_settings import BaseSettings
from functools import lru_cache


class Settings(BaseSettings):
    """
    Uygulama yapılandırma ayarları.
    
    .env dosyasından veya sistem ortam değişkenlerinden otomatik olarak
    değerleri okur. Pydantic ile tip doğrulaması yapılır.
    """

    # Veritabanı ayarları
    DATABASE_URL: str = "postgresql://postgres:your_password@localhost:5432/dueday_db"

    # Uygulama ayarları
    APP_ENV: str = "development"
    APP_TITLE: str = "DueDay API"
    APP_VERSION: str = "1.0.0"

    # JWT Kimlik Dogrulama ayarlari
    SECRET_KEY: str = "change-this-in-production"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 60

    class Config:
        # .env dosyasının yolunu belirt
        env_file = ".env"
        # .env dosyasındaki değerlerin sistem ortam değişkenlerini
        # geçersiz kılmasını engelle (güvenlik için)
        env_file_encoding = "utf-8"


@lru_cache()
def get_settings() -> Settings:
    """
    Yapılandırma ayarlarını döndürür.
    
    @lru_cache dekoratörü sayesinde ayarlar yalnızca bir kez okunur
    ve sonraki çağrılarda önbellekten sunulur (performans optimizasyonu).
    """
    return Settings()
