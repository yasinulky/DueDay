import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:due_day/core/database/database_service.dart';
import 'package:due_day/core/services/service_providers.dart';
import 'package:due_day/data/repositories/sync_repository.dart';
import 'package:due_day/features/assets/data/asset.dart';
import 'package:due_day/features/assets/data/local_asset_repository.dart';
import 'package:due_day/features/assets/domain/asset_repository.dart';
import 'package:due_day/presentation/providers/auth_provider.dart';
import 'package:due_day/presentation/providers/notification_settings_provider.dart';

// ---------------------------------------------------------------------------
// Repository Provider
// ---------------------------------------------------------------------------

/// [AssetRepository]'yi uygulama genelinde erişilebilir kılan provider.
///
/// İsar instance'ını [isarProvider] üzerinden alır ve
/// [LocalAssetRepository]'yi oluşturur.
/// Gelecekte Supabase'e geçiş yapılacağında sadece bu provider değiştirilir.
final assetRepositoryProvider = Provider<AssetRepository>((ref) {
  final isar = ref.watch(isarProvider);
  return LocalAssetRepository(isar);
});

// ---------------------------------------------------------------------------
// Asset List Notifier
// ---------------------------------------------------------------------------

/// Duran varlık (asset) ve garanti listesinin durumunu yöneten AsyncNotifier.
///
/// UI katmanı bu notifier'ı izleyerek (watch) reaktif olarak güncellenir.
/// Ekleme, güncelleme ve silme işlemleri sonrası listeyi otomatik yeniler.
///
/// **Auth Awareness:**
/// `authStateProvider`'ı dinler. Kullanıcı çıkış yaptığında (unauthenticated)
/// state otomatik olarak boş listeye döner — stale veri gösterilmez.
class AssetListNotifier extends AsyncNotifier<List<Asset>> {
  late AssetRepository _repository;

  @override
  Future<List<Asset>> build() async {
    _repository = ref.watch(assetRepositoryProvider);

    // Auth state'i dinle — çıkış yapıldığında otomatik yeniden build
    final authState = ref.watch(authStateProvider);
    if (!authState.isAuthenticated) {
      return []; // Çıkış yapılmış — boş liste döndür
    }

    return _repository.getAllAssets();
  }

  /// Yeni bir varlık (fatura/garanti) ekler, listeyi günceller ve
  /// garanti bitiş hatırlatıcısı kurar.
  Future<void> addAsset(Asset asset) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      await _repository.addAsset(asset);

      // Başarılı kayıt sonrası garanti hatırlatıcısı planla
      // (sadece kullanıcı tercihi AÇIK ise)
      try {
        final isNotifEnabled =
            ref.read(notificationSettingsProvider).valueOrNull ?? true;
        if (isNotifEnabled) {
          final notificationService = ref.read(notificationServiceProvider);
          await notificationService.scheduleAssetWarrantyReminder(asset);
        }
      } catch (e) {
        debugPrint('[AssetProvider] Bildirim planlama hatası: $e');
      }

      return _repository.getAllAssets();
    });
  }

  /// Mevcut bir varlığı günceller ve listeyi yeniler.
  Future<void> updateAsset(Asset asset) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      await _repository.updateAsset(asset);
      return _repository.getAllAssets();
    });
  }

  /// Bir varlığı üç katmanlı akışla siler:
  /// 1. Backend'den sil (SyncRepository → API DELETE)
  /// 2. Isar yerel veritabanından sil
  /// 3. Zamanlanmış garanti bildirimini iptal et
  ///
  /// Hata toleranslı: Backend hatası yerel silmeyi engellemez.
  Future<void> deleteAsset(int id) async {
    // Silme öncesi varlık bilgisini al (itemName ve id gerekecek)
    final asset = await _repository.getAssetById(id);

    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      // 1. Backend'den sil (offline-first: hata olursa sessizce loglanır)
      if (asset != null) {
        try {
          final syncRepo = ref.read(syncRepositoryProvider);
          await syncRepo.deleteAssetFromBackend(asset.itemName);
        } catch (e) {
          debugPrint('[AssetProvider] Backend silme hatası: $e');
        }
      }

      // 2. Isar'dan sil
      await _repository.deleteAsset(id);

      // 3. Zamanlanmış garanti bildirimini iptal et
      try {
        final notificationService = ref.read(notificationServiceProvider);
        await notificationService.cancelWarrantyReminder(id);
      } catch (e) {
        debugPrint('[AssetProvider] Bildirim iptal hatası: $e');
      }

      return _repository.getAllAssets();
    });
  }
}

/// [AssetListNotifier] için AsyncNotifierProvider.
///
/// Kullanım: `ref.watch(assetListProvider)` ile UI'da izlenir.
final assetListProvider = AsyncNotifierProvider<AssetListNotifier, List<Asset>>(
  AssetListNotifier.new,
);

// ---------------------------------------------------------------------------
// Derived / Computed Providers
// ---------------------------------------------------------------------------

/// Garantisi yakında (varsayılan 30 gün) bitecek varlıkları getiren provider.
///
/// UI'da "Garantisi Dolmak Üzere" bölümünde kullanılır.
///
/// **Auth Awareness:**
/// `authStateProvider`'ı dinler. Çıkış yapıldığında boş liste döndürür.
///
/// **Rebuild Davranışı:** `ref.watch(assetRepositoryProvider)` repository
/// değişmediği sürece (ki normalde değişmez) bu provider rebuild olmaz.
/// Sadece `family` parametresi (withinDays) değiştiğinde yeni sorgu çalışır.
final expiringWarrantiesProvider = FutureProvider.family<List<Asset>, int>((
  ref,
  withinDays,
) async {
  // Auth state'i dinle — çıkış yapıldığında otomatik yeniden build
  final authState = ref.watch(authStateProvider);
  if (!authState.isAuthenticated) {
    return []; // Çıkış yapılmış — boş liste döndür
  }

  final repository = ref.watch(assetRepositoryProvider);
  return repository.getAssetsWithExpiringWarranty(withinDays: withinDays);
});

/// Garantisi hâlâ devam eden varlıkları filtreleyen derived provider.
final activeWarrantiesProvider = Provider<AsyncValue<List<Asset>>>((ref) {
  final assetsAsync = ref.watch(assetListProvider);
  final now = DateTime.now();
  return assetsAsync.whenData(
    (assets) => assets.where((a) => a.warrantyEndDate.isAfter(now)).toList(),
  );
});

/// Garantisi bitmiş varlıkları filtreleyen derived provider.
final expiredWarrantiesProvider = Provider<AsyncValue<List<Asset>>>((ref) {
  final assetsAsync = ref.watch(assetListProvider);
  final now = DateTime.now();
  return assetsAsync.whenData(
    (assets) => assets.where((a) => a.warrantyEndDate.isBefore(now)).toList(),
  );
});
