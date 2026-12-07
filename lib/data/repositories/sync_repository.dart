import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:isar/isar.dart';

import 'package:due_day/core/database/database_service.dart';
import 'package:due_day/core/network/api_client.dart';
import 'package:due_day/features/assets/data/asset.dart';
import 'package:due_day/features/subscriptions/data/subscription.dart';

// ---------------------------------------------------------------------------
// Senkronizasyon Repository
// ---------------------------------------------------------------------------

/// Yerel Isar veritabanı ile uzak FastAPI sunucusu arasındaki
/// veri senkronizasyonunu yöneten repository.
///
/// **pushData()**: Yereldeki verileri sunucuya gönderir (Isar → API).
/// **pullData()**: Sunucudaki verileri yerele çeker (API → Isar).
/// **syncAll()**: İkisini sırasıyla çalıştırır.
///
/// Kullanıcı kimliği JWT token üzerinden otomatik belirlenir.
/// AuthInterceptor her isteğe `Authorization: Bearer <TOKEN>` header'ı ekler.
class SyncRepository {
  final Dio _dio;
  final Isar _isar;

  SyncRepository(this._dio, this._isar);

  /// Tarih formatlayıcı — API'nin beklediği `YYYY-MM-DD` formatı.
  static final DateFormat _dateFormat = DateFormat('yyyy-MM-dd');

  // =========================================================================
  // PUSH — Yerel verileri sunucuya gönder
  // =========================================================================

  /// Isar'daki tüm [Asset] ve [Subscription] verilerini API'ye POST eder.
  ///
  /// Her kayıt bağımsız olarak gönderilir. Bir kaydın başarısız olması
  /// diğerlerini durdurmaz; hatalar toplanarak döndürülür.
  ///
  /// Döndürülen [SyncResult]: başarılı ve başarısız kayıt sayıları.
  Future<SyncResult> pushData() async {
    int pushedAssets = 0;
    int pushedSubscriptions = 0;
    final List<String> errors = [];

    // --- Varlıkları Gönder ---
    final assets = await _isar.assets.where().findAll();

    for (final asset in assets) {
      try {
        final json = _assetToApiJson(asset);
        await _dio.post('/assets/', data: json);
        pushedAssets++;
      } on DioException catch (e) {
        final detail = _extractErrorDetail(e);
        errors.add('Asset "${asset.itemName}": $detail');
        debugPrint('[Sync] Asset push hatası: ${asset.itemName} → $detail');
      }
    }

    // --- Abonelikleri Gönder ---
    final subscriptions = await _isar.subscriptions.where().findAll();

    for (final sub in subscriptions) {
      try {
        final json = _subscriptionToApiJson(sub);
        await _dio.post('/subscriptions/', data: json);
        pushedSubscriptions++;
      } on DioException catch (e) {
        final detail = _extractErrorDetail(e);
        errors.add('Subscription "${sub.name}": $detail');
        debugPrint('[Sync] Subscription push hatası: ${sub.name} → $detail');
      }
    }

    return SyncResult(
      pushedAssets: pushedAssets,
      pushedSubscriptions: pushedSubscriptions,
      pulledAssets: 0,
      pulledSubscriptions: 0,
      errors: errors,
    );
  }

  // =========================================================================
  // PULL — Sunucudaki verileri yerele çek
  // =========================================================================

  /// API'den kullanıcıya ait verileri çeker ve yerelde yoksa Isar'a kaydeder.
  ///
  /// Çakışma kontrolü `itemName` (Asset) ve `name` (Subscription)
  /// bazında yapılır — aynı isimde yerel kayıt varsa atlanır.
  Future<SyncResult> pullData() async {
    int pulledAssets = 0;
    int pulledSubscriptions = 0;
    final List<String> errors = [];

    // --- Varlıkları Çek ---
    try {
      final response = await _dio.get('/assets/');
      final List<dynamic> remoteAssets = response.data as List<dynamic>;

      // Mevcut yerel isimleri topla (hızlı arama için Set)
      final localAssets = await _isar.assets.where().findAll();
      final localAssetNames = localAssets.map((a) => a.itemName).toSet();

      for (final remoteJson in remoteAssets) {
        final itemName = remoteJson['item_name'] as String? ?? '';
        if (itemName.isEmpty || localAssetNames.contains(itemName)) {
          continue; // Zaten yerelde var, atla
        }

        // Aynı response'da dönen tekrarlı verileri engellemek için anında Set'e ekle
        localAssetNames.add(itemName);

        final asset = _apiJsonToAsset(remoteJson as Map<String, dynamic>);
        await _isar.writeTxn(() async {
          await _isar.assets.put(asset);
        });
        pulledAssets++;
      }
    } on DioException catch (e) {
      final detail = _extractErrorDetail(e);
      errors.add('Asset pull hatası: $detail');
      debugPrint('[Sync] Asset pull hatası: $detail');
    }

    // --- Abonelikleri Çek ---
    try {
      final response = await _dio.get('/subscriptions/');
      final List<dynamic> remoteSubs = response.data as List<dynamic>;

      final localSubs = await _isar.subscriptions.where().findAll();
      final localSubNames = localSubs.map((s) => s.name).toSet();

      for (final remoteJson in remoteSubs) {
        final name = remoteJson['name'] as String? ?? '';
        if (name.isEmpty || localSubNames.contains(name)) {
          continue;
        }

        // Aynı response'da dönen tekrarlı verileri engellemek için anında Set'e ekle
        localSubNames.add(name);

        final sub = _apiJsonToSubscription(remoteJson as Map<String, dynamic>);
        await _isar.writeTxn(() async {
          await _isar.subscriptions.put(sub);
        });
        pulledSubscriptions++;
      }
    } on DioException catch (e) {
      final detail = _extractErrorDetail(e);
      errors.add('Subscription pull hatası: $detail');
      debugPrint('[Sync] Subscription pull hatası: $detail');
    }

    return SyncResult(
      pushedAssets: 0,
      pushedSubscriptions: 0,
      pulledAssets: pulledAssets,
      pulledSubscriptions: pulledSubscriptions,
      errors: errors,
    );
  }

  // =========================================================================
  // SYNC ALL — Push + Pull sıralı çalıştır
  // =========================================================================

  /// Önce yerel verileri sunucuya gönderir, ardından sunucudan çeker.
  /// İki sonucu birleştirerek tek bir [SyncResult] döndürür.
  Future<SyncResult> syncAll() async {
    final pushResult = await pushData();
    final pullResult = await pullData();

    return SyncResult(
      pushedAssets: pushResult.pushedAssets,
      pushedSubscriptions: pushResult.pushedSubscriptions,
      pulledAssets: pullResult.pulledAssets,
      pulledSubscriptions: pullResult.pulledSubscriptions,
      errors: [...pushResult.errors, ...pullResult.errors],
    );
  }

  // =========================================================================
  // JSON Dönüşüm Yardımcıları
  // =========================================================================

  /// Flutter [Asset] → API `AssetCreate` JSON formatı.
  Map<String, dynamic> _assetToApiJson(Asset asset) {
    return {
      'item_name': asset.itemName,
      'vendor_name': asset.companyVendor,
      'purchase_date': _dateFormat.format(asset.purchaseDate),
      'price': asset.price,
      'warranty_months': asset.warrantyMonths,
      'notes': asset.userCustomNote,
    };
  }

  /// Flutter [Subscription] → API `SubscriptionCreate` JSON formatı.
  Map<String, dynamic> _subscriptionToApiJson(Subscription sub) {
    return {
      'name': sub.name,
      'price': sub.amount,
      'billing_cycle': sub.billingCycle == BillingCycle.monthly
          ? 'aylik'
          : 'yillik',
      'next_billing_date': _dateFormat.format(sub.nextBillingDate),
    };
  }

  /// API JSON → Flutter [Asset] modeli.
  Asset _apiJsonToAsset(Map<String, dynamic> json) {
    final asset = Asset()
      ..itemName = json['item_name'] as String? ?? ''
      ..companyVendor = json['vendor_name'] as String? ?? ''
      ..price = (json['price'] is num)
          ? (json['price'] as num).toDouble()
          : double.tryParse(json['price']?.toString() ?? '0') ?? 0.0
      ..warrantyMonths = json['warranty_months'] as int? ?? 24
      ..userCustomNote = json['notes'] as String?
      ..currency = 'TRY'; // API'de currency alanı yok, varsayılan

    // purchase_date parse
    if (json['purchase_date'] != null) {
      asset.purchaseDate = DateTime.parse(json['purchase_date'] as String);
    } else {
      asset.purchaseDate = DateTime.now();
    }

    // warranty_end_date hesapla (API'den gelmiyor, yerel hesaplama)
    asset.warrantyEndDate = DateTime(
      asset.purchaseDate.year,
      asset.purchaseDate.month + asset.warrantyMonths,
      asset.purchaseDate.day,
    );

    return asset;
  }

  /// API JSON → Flutter [Subscription] modeli.
  Subscription _apiJsonToSubscription(Map<String, dynamic> json) {
    final sub = Subscription()
      ..name = json['name'] as String? ?? ''
      ..amount = (json['price'] is num)
          ? (json['price'] as num).toDouble()
          : double.tryParse(json['price']?.toString() ?? '0') ?? 0.0
      ..currency =
          'TRY' // API'de currency alanı yok, varsayılan
      ..billingCycle = (json['billing_cycle'] == 'yillik')
          ? BillingCycle.yearly
          : BillingCycle.monthly
      ..isActive = true;

    // next_billing_date parse
    if (json['next_billing_date'] != null) {
      sub.nextBillingDate = DateTime.parse(json['next_billing_date'] as String);
    } else {
      sub.nextBillingDate = DateTime.now();
    }

    return sub;
  }

  // =========================================================================
  // DELETE — Backend'den veri sil
  // =========================================================================

  /// Backend'deki varlığı [itemName] ile bulup siler.
  ///
  /// Isar modellerinde backend UUID tutulmadığı için şu akış izlenir:
  /// 1. `GET /assets/` ile kullanıcının tüm varlıklarını çek
  /// 2. `item_name` eşleşen kaydın `id`'sini bul
  /// 3. `DELETE /assets/{id}` isteği gönder
  ///
  /// Hata durumunda (backend erişilemezse) sessizce loglanır —
  /// yerel silme engellenmez (offline-first uyumlu).
  Future<void> deleteAssetFromBackend(String itemName) async {
    try {
      // 1. Tüm varlıkları çek ve item_name ile eşleştir
      final response = await _dio.get('/assets/');
      final List<dynamic> remoteAssets = response.data as List<dynamic>;

      String? backendId;
      for (final asset in remoteAssets) {
        if (asset['item_name'] == itemName) {
          backendId = asset['id']?.toString();
          break;
        }
      }

      if (backendId == null) {
        debugPrint(
          '[Sync] Backend\'de "$itemName" adlı varlık bulunamadı. '
          'Muhtemelen henüz senkronize edilmemiş.',
        );
        return;
      }

      // 2. Backend'den sil
      await _dio.delete('/assets/$backendId');
      debugPrint('[Sync] Backend\'den varlık silindi: "$itemName" ($backendId)');
    } on DioException catch (e) {
      final detail = _extractErrorDetail(e);
      debugPrint('[Sync] Backend asset silme hatası: "$itemName" → $detail');
    }
  }

  /// Backend'deki aboneliği [name] ile bulup siler.
  ///
  /// Aynı akış: GET → name eşleştir → DELETE.
  /// Hata durumunda sessizce loglanır (offline-first uyumlu).
  Future<void> deleteSubscriptionFromBackend(String name) async {
    try {
      // 1. Tüm abonelikleri çek ve name ile eşleştir
      final response = await _dio.get('/subscriptions/');
      final List<dynamic> remoteSubs = response.data as List<dynamic>;

      String? backendId;
      for (final sub in remoteSubs) {
        if (sub['name'] == name) {
          backendId = sub['id']?.toString();
          break;
        }
      }

      if (backendId == null) {
        debugPrint(
          '[Sync] Backend\'de "$name" adlı abonelik bulunamadı. '
          'Muhtemelen henüz senkronize edilmemiş.',
        );
        return;
      }

      // 2. Backend'den sil
      await _dio.delete('/subscriptions/$backendId');
      debugPrint('[Sync] Backend\'den abonelik silindi: "$name" ($backendId)');
    } on DioException catch (e) {
      final detail = _extractErrorDetail(e);
      debugPrint('[Sync] Backend subscription silme hatası: "$name" → $detail');
    }
  }

  // =========================================================================
  // Dahili Yardımcılar
  // =========================================================================

  /// Dio hata yanıtından okunabilir hata mesajı çıkarır.
  String _extractErrorDetail(DioException e) {
    final statusCode = e.response?.statusCode;

    // 400 Bad Request
    if (statusCode == 400) {
      return 'Veri formatında bir sorun var. Lütfen tekrar deneyin.';
    }

    // 401 Unauthorized
    if (statusCode == 401) {
      return 'Oturumunuz sona ermiş olabilir. Lütfen tekrar giriş yapın.';
    }

    // 403 Forbidden
    if (statusCode == 403) {
      return 'Bu işlem için yetkiniz bulunmuyor.';
    }

    // 404 Not Found
    if (statusCode == 404) {
      return 'Kayıt sunucuda bulunamadı.';
    }

    // 409 Conflict — Zaten mevcut kayıt
    if (statusCode == 409) {
      return 'Bu kayıt zaten mevcut.';
    }

    // 422 Validation Error
    if (statusCode == 422) {
      return 'Veri doğrulama hatası.';
    }

    // Backend'den gelen yapılandırılmış hata mesajı
    if (e.response?.data is Map) {
      final detail = (e.response!.data as Map)['detail'];
      if (detail != null) return detail.toString();
    }

    // Bağlantı hataları
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return 'Sunucuya bağlanılamadı.';
    }

    if (e.type == DioExceptionType.connectionError) {
      return 'Sunucuya erişilemiyor.';
    }

    // 5xx Sunucu hataları
    if (statusCode != null && statusCode >= 500) {
      return 'Sunucuda bir sorun oluştu.';
    }

    return 'Bir sorun oluştu.';
  }
}

// ---------------------------------------------------------------------------
// Senkronizasyon Sonucu
// ---------------------------------------------------------------------------

/// Push ve pull işlemlerinin sonucunu taşıyan veri sınıfı.
class SyncResult {
  final int pushedAssets;
  final int pushedSubscriptions;
  final int pulledAssets;
  final int pulledSubscriptions;
  final List<String> errors;

  const SyncResult({
    required this.pushedAssets,
    required this.pushedSubscriptions,
    required this.pulledAssets,
    required this.pulledSubscriptions,
    required this.errors,
  });

  /// Toplam gönderilen kayıt sayısı.
  int get totalPushed => pushedAssets + pushedSubscriptions;

  /// Toplam çekilen kayıt sayısı.
  int get totalPulled => pulledAssets + pulledSubscriptions;

  /// Herhangi bir hata oluşup oluşmadığını kontrol eder.
  bool get hasErrors => errors.isNotEmpty;

  @override
  String toString() =>
      'SyncResult(pushed: $totalPushed, pulled: $totalPulled, errors: ${errors.length})';
}

// ---------------------------------------------------------------------------
// Riverpod Provider
// ---------------------------------------------------------------------------

/// [SyncRepository]'yi uygulama genelinde erişilebilir kılan provider.
///
/// [dioProvider] ve [isarProvider] bağımlılıklarını enjekte eder.
final syncRepositoryProvider = Provider<SyncRepository>((ref) {
  final dio = ref.watch(dioProvider);
  final isar = ref.watch(isarProvider);
  return SyncRepository(dio, isar);
});
