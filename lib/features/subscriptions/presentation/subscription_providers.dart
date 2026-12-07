import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:due_day/core/database/database_service.dart';
import 'package:due_day/core/services/service_providers.dart';
import 'package:due_day/data/repositories/sync_repository.dart';
import 'package:due_day/features/subscriptions/data/subscription.dart';
import 'package:due_day/features/subscriptions/data/local_subscription_repository.dart';
import 'package:due_day/features/subscriptions/domain/subscription_repository.dart';
import 'package:due_day/presentation/providers/auth_provider.dart';
import 'package:due_day/presentation/providers/notification_settings_provider.dart';

// ---------------------------------------------------------------------------
// Repository Provider
// ---------------------------------------------------------------------------

/// [SubscriptionRepository]'yi uygulama genelinde erişilebilir kılan provider.
///
/// İsar instance'ını [isarProvider] üzerinden alır ve
/// [LocalSubscriptionRepository]'yi oluşturur.
/// Gelecekte Supabase'e geçiş yapılacağında sadece bu provider değiştirilir.
final subscriptionRepositoryProvider = Provider<SubscriptionRepository>((ref) {
  final isar = ref.watch(isarProvider);
  return LocalSubscriptionRepository(isar);
});

// ---------------------------------------------------------------------------
// Subscription List Notifier
// ---------------------------------------------------------------------------

/// Abonelik listesinin durumunu (state) yöneten AsyncNotifier.
///
/// UI katmanı bu notifier'ı izleyerek (watch) reaktif olarak güncellenir.
/// Ekleme, güncelleme ve silme işlemleri sonrası listeyi otomatik yeniler.
///
/// **Auth Awareness:**
/// `authStateProvider`'ı dinler. Kullanıcı çıkış yaptığında (unauthenticated)
/// state otomatik olarak boş listeye döner — stale veri gösterilmez.
class SubscriptionListNotifier extends AsyncNotifier<List<Subscription>> {
  late SubscriptionRepository _repository;

  @override
  Future<List<Subscription>> build() async {
    _repository = ref.watch(subscriptionRepositoryProvider);

    // Auth state'i dinle — çıkış yapıldığında otomatik yeniden build
    final authState = ref.watch(authStateProvider);
    if (!authState.isAuthenticated) {
      return []; // Çıkış yapılmış — boş liste döndür
    }

    return _repository.getAllSubscriptions();
  }

  /// Yeni bir abonelik ekler, listeyi günceller ve bildirim hatırlatıcısı kurar.
  Future<void> addSubscription(Subscription subscription) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      await _repository.addSubscription(subscription);

      // Başarılı kayıt sonrası bildirim hatırlatıcısı planla
      // (sadece kullanıcı tercihi AÇIK ise)
      try {
        final isNotifEnabled =
            ref.read(notificationSettingsProvider).valueOrNull ?? true;
        if (isNotifEnabled) {
          final notificationService = ref.read(notificationServiceProvider);
          await notificationService.scheduleSubscriptionReminder(subscription);
        }
      } catch (e) {
        debugPrint('[SubscriptionProvider] Bildirim planlama hatası: $e');
      }

      return _repository.getAllSubscriptions();
    });
  }

  /// Mevcut bir aboneliği günceller ve listeyi yeniler.
  Future<void> updateSubscription(Subscription subscription) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      await _repository.updateSubscription(subscription);
      return _repository.getAllSubscriptions();
    });
  }

  /// Bir aboneliği üç katmanlı akışla siler:
  /// 1. Backend'den sil (SyncRepository → API DELETE)
  /// 2. Isar yerel veritabanından sil
  /// 3. Zamanlanmış abonelik hatırlatıcısını iptal et
  ///
  /// Hata toleranslı: Backend hatası yerel silmeyi engellemez.
  /// Başarılı silme sonrası `totalMonthlyCostProvider` invalidate edilir.
  Future<void> deleteSubscription(int id) async {
    // Silme öncesi abonelik bilgisini al (name ve id gerekecek)
    final subscription = await _repository.getSubscriptionById(id);

    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      // 1. Backend'den sil (offline-first: hata olursa sessizce loglanır)
      if (subscription != null) {
        try {
          final syncRepo = ref.read(syncRepositoryProvider);
          await syncRepo.deleteSubscriptionFromBackend(subscription.name);
        } catch (e) {
          debugPrint('[SubscriptionProvider] Backend silme hatası: $e');
        }
      }

      // 2. Isar'dan sil
      await _repository.deleteSubscription(id);

      // 3. Zamanlanmış abonelik bildirimini iptal et
      try {
        final notificationService = ref.read(notificationServiceProvider);
        await notificationService.cancelSubscriptionReminder(id);
      } catch (e) {
        debugPrint('[SubscriptionProvider] Bildirim iptal hatası: $e');
      }

      // Aylık maliyet hesabını yenile
      ref.invalidate(totalMonthlyCostProvider);

      return _repository.getAllSubscriptions();
    });
  }

  /// Bir aboneliğin aktiflik durumunu değiştirir.
  Future<void> toggleSubscriptionStatus(int id) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final subscription = await _repository.getSubscriptionById(id);
      if (subscription != null) {
        subscription.isActive = !subscription.isActive;
        await _repository.updateSubscription(subscription);
      }
      return _repository.getAllSubscriptions();
    });
  }
}

/// [SubscriptionListNotifier] için AsyncNotifierProvider.
///
/// Kullanım: `ref.watch(subscriptionListProvider)` ile UI'da izlenir.
final subscriptionListProvider =
    AsyncNotifierProvider<SubscriptionListNotifier, List<Subscription>>(
      SubscriptionListNotifier.new,
    );

// ---------------------------------------------------------------------------
// Derived / Computed Providers
// ---------------------------------------------------------------------------

/// Aktif aboneliklerin toplam aylık maliyetini hesaplayan derived provider.
///
/// **Auth Awareness:**
/// `authStateProvider`'ı dinler. Çıkış yapıldığında 0.0 döndürür.
///
/// **Rebuild Davranışı:** Bu FutureProvider `authStateProvider` veya
/// `subscriptionRepositoryProvider` değiştiğinde yeniden çalışır.
final totalMonthlyCostProvider = FutureProvider<double>((ref) async {
  // Auth state'i dinle — çıkış yapıldığında otomatik yeniden build
  final authState = ref.watch(authStateProvider);
  if (!authState.isAuthenticated) {
    return 0.0; // Çıkış yapılmış — sıfır maliyet döndür
  }

  final repository = ref.watch(subscriptionRepositoryProvider);
  return repository.getTotalMonthlyCost();
});

/// Sadece aktif abonelikleri filtreleyen derived provider.
final activeSubscriptionsProvider = Provider<AsyncValue<List<Subscription>>>((
  ref,
) {
  final subscriptionsAsync = ref.watch(subscriptionListProvider);
  return subscriptionsAsync.whenData(
    (subscriptions) => subscriptions.where((s) => s.isActive).toList(),
  );
});
