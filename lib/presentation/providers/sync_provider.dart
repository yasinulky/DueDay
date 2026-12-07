import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:due_day/data/repositories/sync_repository.dart';
import 'package:due_day/features/assets/presentation/asset_providers.dart';
import 'package:due_day/features/subscriptions/presentation/subscription_providers.dart';

// ---------------------------------------------------------------------------
// Senkronizasyon Durumu (State)
// ---------------------------------------------------------------------------

/// Senkronizasyon işleminin olası durumlarını temsil eden sealed class.
///
/// UI katmanı bu duruma göre buton görünümünü ve bildirim mesajlarını
/// belirler (loading spinner, başarı SnackBar, hata SnackBar).
sealed class SyncState {
  const SyncState();
}

/// Henüz senkronizasyon başlatılmadı (varsayılan durum).
class SyncInitial extends SyncState {
  const SyncInitial();
}

/// Senkronizasyon devam ediyor.
class SyncLoading extends SyncState {
  /// Kullanıcıya gösterilecek ilerleme mesajı.
  final String message;
  const SyncLoading({this.message = 'Eşitleniyor…'});
}

/// Senkronizasyon başarıyla tamamlandı.
class SyncSuccess extends SyncState {
  /// İşlem istatistikleri.
  final SyncResult result;
  const SyncSuccess(this.result);
}

/// Senkronizasyon sırasında hata oluştu.
class SyncError extends SyncState {
  /// Hata mesajı.
  final String message;
  const SyncError(this.message);
}

// ---------------------------------------------------------------------------
// Senkronizasyon Notifier
// ---------------------------------------------------------------------------

/// Senkronizasyon işlemlerini yöneten ve UI'a durum bildiren StateNotifier.
///
/// Arayüzden `syncAll()` metodu tetiklenir. İşlem sırasında durum
/// [SyncLoading] → [SyncSuccess] veya [SyncError] şeklinde değişir.
///
/// İşlem başarılı olduğunda, varlık ve abonelik listesi provider'larını
/// otomatik olarak `invalidate` eder; böylece liste ekranları yeni
/// verilerle yenilenir.
class SyncNotifier extends StateNotifier<SyncState> {
  final Ref _ref;

  SyncNotifier(this._ref) : super(const SyncInitial());

  /// Tüm senkronizasyon akışını çalıştırır (push + pull).
  ///
  /// 1. Durumu [SyncLoading] yap → UI'da spinner gösterilir.
  /// 2. [SyncRepository.syncAll()] çağır.
  /// 3. Sonuca göre [SyncSuccess] veya [SyncError] durumuna geç.
  /// 4. Başarı durumunda liste provider'larını invalidate et.
  Future<void> syncAll() async {
    // Zaten yükleniyor durumundaysa tekrar çalıştırma
    if (state is SyncLoading) return;

    state = const SyncLoading(message: 'Veriler eşitleniyor…');

    try {
      final syncRepo = _ref.read(syncRepositoryProvider);
      final result = await syncRepo.syncAll();

      if (result.hasErrors && result.totalPushed == 0 && result.totalPulled == 0) {
        // Tamamen başarısız
        state = SyncError(
          'Senkronizasyon başarısız: ${result.errors.first}',
        );
      } else {
        // Kısmi veya tam başarı
        state = SyncSuccess(result);

        // Liste provider'larını yenile — ekranlar otomatik güncellenir
        _ref.invalidate(assetListProvider);
        _ref.invalidate(subscriptionListProvider);
        _ref.invalidate(totalMonthlyCostProvider);
      }
    } catch (e) {
      state = SyncError('Bağlantı hatası: $e');
    }
  }
}

// ---------------------------------------------------------------------------
// Riverpod Provider
// ---------------------------------------------------------------------------

/// [SyncNotifier] için StateNotifierProvider.
///
/// **Kullanım:**
/// - Durum izleme: `ref.watch(syncProvider)` → `SyncState`
/// - Tetikleme: `ref.read(syncProvider.notifier).syncAll()`
final syncProvider = StateNotifierProvider<SyncNotifier, SyncState>((ref) {
  return SyncNotifier(ref);
});
