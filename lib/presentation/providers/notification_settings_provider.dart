import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:due_day/core/services/service_providers.dart';
import 'package:due_day/features/assets/presentation/asset_providers.dart';
import 'package:due_day/features/subscriptions/presentation/subscription_providers.dart';

// ---------------------------------------------------------------------------
// Bildirim Tercihi Yönetimi
// ---------------------------------------------------------------------------

/// SharedPreferences anahtarı — bildirim açık/kapalı durumu.
const String _kNotificationsEnabled = 'notifications_enabled';

/// Bildirim tercihini yöneten AsyncNotifier.
///
/// **Sorumlulukları:**
/// - SharedPreferences üzerinden bildirim tercihi okuma/yazma
/// - Açma: OS izni iste → mevcut tüm alarmları yeniden kur
/// - Kapama: Tüm alarmları iptal et → tercihi kaydet
///
/// Varsayılan değer: `true` (ilk kurulumda bildirimler açık).
///
/// **Platform güvenliği:** SharedPreferences erişilemediğinde (ör. Windows
/// masaüstü) in-memory flag kullanılır — uygulama çökmez.
class NotificationSettingsNotifier extends AsyncNotifier<bool> {
  /// SharedPreferences erişilemediğinde in-memory yedek değer.
  bool _inMemoryValue = true;

  @override
  Future<bool> build() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getBool(_kNotificationsEnabled) ?? true;
      _inMemoryValue = value;
      return value;
    } catch (e) {
      debugPrint(
        '[NotificationSettings] SharedPreferences okunamadı: $e. '
        'In-memory değer kullanılıyor: $_inMemoryValue',
      );
      return _inMemoryValue;
    }
  }

  /// Tercihi SharedPreferences'a güvenli şekilde kaydetmeye çalışır.
  /// Hata olursa sessizce loglar (in-memory state zaten güncellendi).
  Future<void> _savePref(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kNotificationsEnabled, value);
    } catch (e) {
      debugPrint(
        '[NotificationSettings] SharedPreferences yazılamadı: $e. '
        'Tercih sadece bellekte saklanıyor.',
      );
    }
  }

  /// Bildirimleri açar.
  ///
  /// 1. OS bildirim izni istenir
  /// 2. İzin verilirse mevcut tüm abonelik ve varlıklar taranarak
  ///    gerekli alarmlar yeniden kurulur
  /// 3. Tercih SharedPreferences'a kaydedilir
  Future<void> enable() async {
    try {
      final notificationService = ref.read(notificationServiceProvider);

      // OS izni iste
      final granted = await notificationService.requestPermissions();
      if (!granted) {
        debugPrint(
          '[NotificationSettings] OS izni reddedildi, '
          'bildirimler açılamadı.',
        );
        return;
      }

      // State ve in-memory değeri güncelle
      _inMemoryValue = true;
      state = const AsyncData(true);

      // Tercihi kaydet
      await _savePref(true);

      // Mevcut aboneliklerin alarmlarını yeniden kur
      final subsAsync = ref.read(subscriptionListProvider);
      final subs = subsAsync.valueOrNull ?? [];
      for (final sub in subs) {
        if (sub.isActive) {
          await notificationService.scheduleSubscriptionReminder(sub);
        }
      }

      // Mevcut varlıkların garanti alarmlarını yeniden kur
      final assetsAsync = ref.read(assetListProvider);
      final assets = assetsAsync.valueOrNull ?? [];
      for (final asset in assets) {
        await notificationService.scheduleAssetWarrantyReminder(asset);
      }

      debugPrint('[NotificationSettings] Bildirimler açıldı ve alarmlar kuruldu.');
    } catch (e) {
      debugPrint('[NotificationSettings] Bildirim açma hatası: $e');
      // Hata durumunda bile state'i güncelle (UI'ın takılmaması için)
      state = AsyncError(e, StackTrace.current);
    }
  }

  /// Bildirimleri kapatır.
  ///
  /// 1. Tüm zamanlanmış alarmlar iptal edilir
  /// 2. Tercih SharedPreferences'a kaydedilir
  Future<void> disable() async {
    try {
      final notificationService = ref.read(notificationServiceProvider);

      // Tüm alarmları iptal et
      await notificationService.cancelAll();

      // State ve in-memory değeri güncelle
      _inMemoryValue = false;
      state = const AsyncData(false);

      // Tercihi kaydet
      await _savePref(false);

      debugPrint('[NotificationSettings] Bildirimler kapatıldı.');
    } catch (e) {
      debugPrint('[NotificationSettings] Bildirim kapama hatası: $e');
      // cancelAll başarısız olsa bile tercihi kaydet
      _inMemoryValue = false;
      state = const AsyncData(false);
      await _savePref(false);
    }
  }

  /// Mevcut bildirim tercih durumunu senkron olarak döndürür.
  bool get isEnabled => state.valueOrNull ?? _inMemoryValue;
}

/// [NotificationSettingsNotifier] için AsyncNotifierProvider.
///
/// Kullanım:
/// ```dart
/// final isEnabled = ref.watch(notificationSettingsProvider).valueOrNull ?? true;
/// await ref.read(notificationSettingsProvider.notifier).enable();
/// ```
final notificationSettingsProvider =
    AsyncNotifierProvider<NotificationSettingsNotifier, bool>(
  NotificationSettingsNotifier.new,
);
