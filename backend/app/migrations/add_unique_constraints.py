# ============================================
# DueDay Backend - Unique Constraint Migration
# ============================================
# Bu script, mevcut veritabanına UPSERT mantığı için
# gerekli unique constraint'leri ekler.
#
# Çalıştırma:
#   cd backend
#   python -m app.migrations.add_unique_constraints
#
# Bu script güvenli bir şekilde çalışır:
#   - Constraint zaten varsa hata vermez (IF NOT EXISTS)
#   - Önce mevcut duplicate kayıtları temizler
#   - Transaction içinde çalışır (hata olursa rollback)
# ============================================

from sqlalchemy import text

from app.db.database import engine


def clean_duplicate_assets(conn):
    """
    Assets tablosundaki duplicate kayıtları temizler.
    Aynı (user_id, item_name) kombinasyonuna sahip kayıtlardan
    en eski olanı (ilk oluşturulan) korunur, diğerleri silinir.
    """
    print("  [1/2] Duplicate asset kayitlari kontrol ediliyor...")

    result = conn.execute(text("""
        SELECT user_id, item_name, COUNT(*) as cnt
        FROM assets
        GROUP BY user_id, item_name
        HAVING COUNT(*) > 1
    """))
    duplicates = result.fetchall()

    if not duplicates:
        print("        Duplicate asset bulunamadi. ✓")
        return 0

    total_deleted = 0
    for row in duplicates:
        user_id, item_name, count = row
        print(f"        Duplicate bulundu: user={user_id}, item='{item_name}' ({count} kayit)")

        # En eski kaydı (created_at ASC) koru, diğerlerini sil
        conn.execute(text("""
            DELETE FROM assets
            WHERE id IN (
                SELECT id FROM assets
                WHERE user_id = :user_id AND item_name = :item_name
                ORDER BY created_at ASC
                OFFSET 1
            )
        """), {"user_id": user_id, "item_name": item_name})
        deleted = count - 1
        total_deleted += deleted

    print(f"        Toplam {total_deleted} duplicate asset silindi. ✓")
    return total_deleted


def clean_duplicate_subscriptions(conn):
    """
    Subscriptions tablosundaki duplicate kayıtları temizler.
    Aynı (user_id, name) kombinasyonuna sahip kayıtlardan
    en eski olanı korunur, diğerleri silinir.
    """
    print("  [2/2] Duplicate subscription kayitlari kontrol ediliyor...")

    result = conn.execute(text("""
        SELECT user_id, name, COUNT(*) as cnt
        FROM subscriptions
        GROUP BY user_id, name
        HAVING COUNT(*) > 1
    """))
    duplicates = result.fetchall()

    if not duplicates:
        print("        Duplicate subscription bulunamadi. ✓")
        return 0

    total_deleted = 0
    for row in duplicates:
        user_id, name, count = row
        print(f"        Duplicate bulundu: user={user_id}, name='{name}' ({count} kayit)")

        # En eski kaydı koru, diğerlerini sil
        conn.execute(text("""
            DELETE FROM subscriptions
            WHERE id IN (
                SELECT id FROM subscriptions
                WHERE user_id = :user_id AND name = :name
                ORDER BY created_at ASC
                OFFSET 1
            )
        """), {"user_id": user_id, "name": name})
        deleted = count - 1
        total_deleted += deleted

    print(f"        Toplam {total_deleted} duplicate subscription silindi. ✓")
    return total_deleted


def add_unique_constraints(conn):
    """
    Veritabanına unique constraint'leri ekler.
    Constraint zaten varsa hata vermez.
    """
    print("\n  Unique constraint'ler ekleniyor...")

    # Assets: (user_id, item_name) unique constraint
    try:
        conn.execute(text("""
            ALTER TABLE assets
            ADD CONSTRAINT uix_user_asset_name
            UNIQUE (user_id, item_name)
        """))
        print("    ✓ assets.uix_user_asset_name eklendi")
    except Exception as e:
        if "already exists" in str(e).lower():
            conn.execute(text("ROLLBACK"))
            print("    ✓ assets.uix_user_asset_name zaten mevcut")
        else:
            raise

    # Subscriptions: (user_id, name) unique constraint
    try:
        conn.execute(text("""
            ALTER TABLE subscriptions
            ADD CONSTRAINT uix_user_subscription_name
            UNIQUE (user_id, name)
        """))
        print("    ✓ subscriptions.uix_user_subscription_name eklendi")
    except Exception as e:
        if "already exists" in str(e).lower():
            conn.execute(text("ROLLBACK"))
            print("    ✓ subscriptions.uix_user_subscription_name zaten mevcut")
        else:
            raise


def run_migration():
    """Ana migration fonksiyonu."""
    print("=" * 50)
    print("DueDay - Unique Constraint Migration")
    print("=" * 50)

    with engine.begin() as conn:
        # 1. Önce mevcut duplicate'ları temizle
        print("\n[ADIM 1] Mevcut duplicate kayitlar temizleniyor...")
        clean_duplicate_assets(conn)
        clean_duplicate_subscriptions(conn)

    # 2. Constraint'leri ayrı transaction'da ekle
    # (Her constraint kendi transaction'ında olmalı)
    print("\n[ADIM 2] Veritabani constraint'leri ekleniyor...")

    with engine.connect() as conn:
        # Assets constraint
        try:
            conn.execute(text("""
                ALTER TABLE assets
                ADD CONSTRAINT uix_user_asset_name
                UNIQUE (user_id, item_name)
            """))
            conn.commit()
            print("  ✓ assets.uix_user_asset_name eklendi")
        except Exception as e:
            conn.rollback()
            if "already exists" in str(e).lower():
                print("  ✓ assets.uix_user_asset_name zaten mevcut")
            else:
                print(f"  ✗ assets constraint hatasi: {e}")
                raise

        # Subscriptions constraint
        try:
            conn.execute(text("""
                ALTER TABLE subscriptions
                ADD CONSTRAINT uix_user_subscription_name
                UNIQUE (user_id, name)
            """))
            conn.commit()
            print("  ✓ subscriptions.uix_user_subscription_name eklendi")
        except Exception as e:
            conn.rollback()
            if "already exists" in str(e).lower():
                print("  ✓ subscriptions.uix_user_subscription_name zaten mevcut")
            else:
                print(f"  ✗ subscriptions constraint hatasi: {e}")
                raise

    print("\n" + "=" * 50)
    print("Migration basariyla tamamlandi! ✓")
    print("=" * 50)


if __name__ == "__main__":
    run_migration()
