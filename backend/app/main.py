# ============================================
# DueDay Backend - Ana Uygulama Motoru
# ============================================
# FastAPI uygulamasını başlatır, CORS ayarlarını yapar,
# veritabanı tablolarını oluşturur ve rotaları bağlar.
#
# Çalıştırma:
#   uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
#
# Swagger UI:
#   http://localhost:8000/docs
#
# ReDoc:
#   http://localhost:8000/redoc
# ============================================

from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.core.config import get_settings
from app.core.responses import UTF8JSONResponse
from app.db.database import engine, Base
from app.routers import users, assets, subscriptions, auth

# Tüm modelleri içe aktar - metadata.create_all'ın tabloları görebilmesi için
from app.db import models  # noqa: F401

# Yapılandırma ayarlarını al
settings = get_settings()


# ============================================
# Uygulama Yaşam Döngüsü (Lifespan)
# ============================================
@asynccontextmanager
async def lifespan(app: FastAPI):
    """
    Uygulama başlatılırken ve kapatılırken çalışacak işlemler.

    Startup:
      - Veritabanı tablolarını otomatik oluşturur (yoksa).
      - Production'da Alembic migration kullanılması önerilir.

    Shutdown:
      - Kaynakları temizler ve bağlantıları kapatır.
    """
    # === STARTUP ===
    print("DueDay API baslatiliyor...")
    print(f"Ortam: {settings.APP_ENV}")
    print(f"Veritabani: {settings.DATABASE_URL.split('@')[-1]}")  # Şifreyi gizle

    # Veritabanı tablolarını oluştur (yoksa)
    # NOT: Production ortamında Alembic migration tercih edilmelidir.
    Base.metadata.create_all(bind=engine)
    print("Veritabani tablolari hazir.")

    yield  # Uygulama çalışır durumda

    # === SHUTDOWN ===
    print("DueDay API kapatiliyor...")
    engine.dispose()  # Bağlantı havuzunu temizle
    print("Veritabani baglantilari kapatildi.")


# ============================================
# FastAPI Uygulaması
# ============================================
app = FastAPI(
    title=settings.APP_TITLE,
    version=settings.APP_VERSION,
    description=(
        "DueDay mobil uygulaması için RESTful API.\n\n"
        "Bu API, kullanıcıların varlıklarını (ürün, garanti bilgileri) ve "
        "aboneliklerini (Netflix, Spotify vb.) yönetmelerini sağlar.\n\n"
        "**Teknolojiler:** FastAPI, PostgreSQL, SQLAlchemy, Pydantic"
    ),
    # Swagger UI'da API endpoint'lerini gruplamak için
    openapi_tags=[
        {
            "name": "Kimlik Dogrulama",
            "description": "Kullanici kaydi ve giris islemleri (JWT).",
        },
        {
            "name": "Kullanicilar",
            "description": "Kullanici hesap yonetimi islemleri.",
        },
        {
            "name": "Varliklar",
            "description": "Urun ve garanti bilgileri yonetimi (CRUD).",
        },
        {
            "name": "Abonelikler",
            "description": "Dijital abonelik takibi ve yonetimi (CRUD).",
        },
    ],
    lifespan=lifespan,
    # Tüm endpoint'ler varsayılan olarak UTF8JSONResponse kullanacak
    default_response_class=UTF8JSONResponse,
)


# ============================================
# CORS Middleware Ayarları
# ============================================
# Flutter uygulamasının bu API'ye sorunsuz istek atabilmesi için
# Cross-Origin Resource Sharing (CORS) yapılandırması.
#
# ⚠️ GÜVENLİK NOTU:
# allow_origins=["*"] yalnızca geliştirme ortamında kullanılmalıdır.
# Production'da bunu Flutter uygulamanızın alan adıyla sınırlayın:
#   allow_origins=["https://dueday.app", "https://api.dueday.app"]
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # Geliştirme ortamı için tüm origin'lere izin ver
    allow_credentials=True,
    allow_methods=["*"],   # Tüm HTTP metodlarına izin ver (GET, POST, PATCH, DELETE)
    allow_headers=["*"],   # Tüm başlıklara izin ver (Authorization, Content-Type vb.)
)


# ============================================
# API Rotalarını Bağla
# ============================================
# Her router kendi prefix'i altında çalışır.
# Versiyon prefixi (v1) gelecekteki API değişikliklerinde
# geriye dönük uyumluluğu korur.
app.include_router(
    auth.router,
    prefix="/api/v1/auth",
    tags=["Kimlik Dogrulama"],
)
app.include_router(
    users.router,
    prefix="/api/v1/users",
    tags=["Kullanicilar"],
)
app.include_router(
    assets.router,
    prefix="/api/v1/assets",
    tags=["Varliklar"],
)
app.include_router(
    subscriptions.router,
    prefix="/api/v1/subscriptions",
    tags=["Abonelikler"],
)


# ============================================
# Kök Dizin Rotası (Health Check)
# ============================================
@app.get(
    "/",
    summary="API Durum Kontrolü",
    description="API'nin aktif olup olmadığını kontrol eder.",
    tags=["Sistem"],
)
def root():
    """
    API'nin sağlık durumunu döndürür.
    Flutter uygulaması bu endpoint'i bağlantı kontrolü için kullanabilir.
    """
    return {
        "mesaj": "DueDay API Aktif",
        "status": "200 OK",
        "versiyon": settings.APP_VERSION,
        "ortam": settings.APP_ENV,
    }


@app.get(
    "/health",
    summary="Sağlık Kontrolü (Detaylı)",
    description="Veritabanı bağlantısı dahil detaylı sağlık kontrolü.",
    tags=["Sistem"],
)
def health_check():
    """
    Detaylı sağlık kontrolü.
    Veritabanı bağlantısının aktif olduğunu doğrular.
    """
    try:
        # Basit bir sorgu ile veritabanı bağlantısını test et
        from sqlalchemy import text
        with engine.connect() as conn:
            conn.execute(text("SELECT 1"))
        db_status = "bağlı"
    except Exception as e:
        db_status = f"hata: {str(e)}"

    return {
        "api": "aktif",
        "veritabani": db_status,
        "versiyon": settings.APP_VERSION,
    }
