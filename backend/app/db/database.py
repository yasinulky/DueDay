# ============================================
# DueDay Backend - Veritabanı Bağlantı Katmanı
# ============================================
# PostgreSQL ile SQLAlchemy bağlantısını yönetir.
# Oturum (session) yaşam döngüsünü kontrol eder.
# ============================================

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker, declarative_base

from app.core.config import get_settings

# Yapılandırma ayarlarını al
settings = get_settings()

# ============================================
# SQLAlchemy Motor (Engine) Oluşturma
# ============================================
# - pool_pre_ping: Bağlantı havuzundaki kopmuş bağlantıları tespit eder
#   ve otomatik olarak yeniler (güvenilirlik için kritik).
# - pool_size: Bağlantı havuzunda tutulacak aktif bağlantı sayısı.
# - max_overflow: pool_size dolduğunda açılabilecek ek bağlantı sayısı.
# - echo: SQL sorgularını loglamak için (sadece development'ta True yapın).
engine = create_engine(
    settings.DATABASE_URL,
    pool_pre_ping=True,
    pool_size=10,
    max_overflow=20,
    echo=(settings.APP_ENV == "development"),
)

# ============================================
# Oturum Fabrikası (Session Factory)
# ============================================
# - autocommit=False: İşlemleri manuel olarak commit etmemizi sağlar
#   (veri bütünlüğü için önemli).
# - autoflush=False: Otomatik flush'ı kapatarak performans artırır
#   ve beklenmedik veritabanı yazımlarını önler.
SessionLocal = sessionmaker(
    bind=engine,
    autocommit=False,
    autoflush=False,
)

# ============================================
# Taban Model Sınıfı
# ============================================
# Tüm SQLAlchemy modelleri bu sınıftan türetilir.
# Bu, metadata.create_all() ile tüm tabloların otomatik
# oluşturulmasını sağlar.
Base = declarative_base()


# ============================================
# Veritabanı Oturumu Bağımlılık Enjeksiyonu
# ============================================
def get_db():
    """
    FastAPI'nin Dependency Injection sistemi için veritabanı oturumu sağlar.

    Bu fonksiyon bir generator'dır:
    - Her istek için yeni bir oturum (session) açar.
    - İstek tamamlandığında oturumu güvenli bir şekilde kapatır.
    - Hata durumunda otomatik rollback yapılır (finally bloğunda).

    Kullanım (endpoint'lerde):
        @router.get("/items")
        def get_items(db: Session = Depends(get_db)):
            ...
    """
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()
