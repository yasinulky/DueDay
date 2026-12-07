import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'package:due_day/features/assets/data/asset.dart';
import 'package:due_day/features/subscriptions/data/subscription.dart';

/// Cihaz içi yerel bildirim yönetim servisi.
///
/// Android bildirim kanalı oluşturma, iOS izin isteme,
/// zamanlanmış abonelik hatırlatıcıları ve garanti uyarıları sağlar.
///
/// Sunucu gerektirmez — tüm bildirimler cihaz üzerinde planlanır.
class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  // Android bildirim kanal bilgileri
  static const String _channelId = 'due_day_reminders';
  static const String _channelName = 'Hatırlatıcılar';
  static const String _channelDescription =
      'Abonelik yenileme ve garanti bitiş hatırlatmaları';

  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  // -------------------------------------------------------------------------
  // Başlatma (Initialization)
  // -------------------------------------------------------------------------

  /// Bildirim motorunu platforma göre yapılandırır.
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      // Timezone veritabanını yükle (zonedSchedule için zorunlu)
      tz.initializeTimeZones();

      // Android ayarları
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );

      // iOS / macOS ayarları
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
      );

      await _plugin.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: _onNotificationTapped,
      );

      // Android bildirim kanalını oluştur
      await _createAndroidChannel();

      _isInitialized = true;
      debugPrint('[NotificationService] Başarıyla başlatıldı.');
    } catch (e, stack) {
      debugPrint('[NotificationService] Başlatma hatası: $e');
      debugPrint('[NotificationService] Stack: $stack');
    }
  }

  /// Android için yüksek öncelikli bildirim kanalı oluşturur.
  Future<void> _createAndroidChannel() async {
    const channel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: _channelDescription,
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
    );

    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  }

  /// Bildirime tıklandığında çalışacak callback.
  void _onNotificationTapped(NotificationResponse response) {
    debugPrint(
      '[NotificationService] Bildirime tıklandı: '
      'id=${response.id}, payload=${response.payload}',
    );
  }

  // -------------------------------------------------------------------------
  // İzin Yönetimi
  // -------------------------------------------------------------------------

  /// iOS ve Android 13+ için bildirim izni ister.
  ///
  /// `true` döndürürse izin verilmiştir. `false` döndürürse
  /// kullanıcı izni reddetmiştir veya platform desteklemiyordur.
  Future<bool> requestPermissions() async {
    try {
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        final granted = await androidPlugin.requestNotificationsPermission();
        if (granted != true) {
          debugPrint('[NotificationService] Android bildirim izni reddedildi.');
          return false;
        }
      }

      final iosPlugin = _plugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>();
      if (iosPlugin != null) {
        final granted = await iosPlugin.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        if (granted != true) {
          debugPrint('[NotificationService] iOS bildirim izni reddedildi.');
          return false;
        }
      }

      debugPrint('[NotificationService] Bildirim izni verildi.');
      return true;
    } catch (e) {
      debugPrint('[NotificationService] İzin isteme hatası: $e');
      return false;
    }
  }

  /// Mevcut bildirim izin durumunu kontrol eder (izin istemeden).
  ///
  /// Android 13+ ve iOS için izin durumunu sorgular.
  /// İzin verilmişse `true`, reddedilmişse veya sorgulanamazsa `false` döner.
  Future<bool> checkPermissionStatus() async {
    try {
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        final areEnabled =
            await androidPlugin.areNotificationsEnabled() ?? false;
        debugPrint(
          '[NotificationService] Android bildirim durumu: '
          '${areEnabled ? "aktif" : "kapalı"}',
        );
        return areEnabled;
      }

      // iOS için checkPermissions kullan
      final iosPlugin = _plugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>();
      if (iosPlugin != null) {
        final granted = await iosPlugin.checkPermissions();
        final isEnabled = granted?.isEnabled ?? false;
        debugPrint(
          '[NotificationService] iOS bildirim durumu: '
          '${isEnabled ? "aktif" : "kapalı"}',
        );
        return isEnabled;
      }

      return true; // Diğer platformlar için varsayılan
    } catch (e) {
      debugPrint('[NotificationService] İzin durumu sorgulanamadı: $e');
      return false;
    }
  }

  /// Bildirim izni reddedildiğinde gösterilebilecek açıklayıcı mesaj.
  String getPermissionStatusMessage(bool isGranted) {
    if (isGranted) {
      return 'Bildirimler aktif. Abonelik ve garanti hatırlatıcıları alacaksınız.';
    }
    return 'Bildirim izni kapalı. Hatırlatıcıları alabilmek için '
        'Ayarlar > Uygulamalar > DueDay > Bildirimler bölümünden '
        'bildirimleri açabilirsiniz.';
  }

  // -------------------------------------------------------------------------
  // Abonelik Hatırlatıcısı
  // -------------------------------------------------------------------------

  /// Bir aboneliğin yenileme tarihinden **3 gün önce sabah 09:00'da**
  /// çalışacak zamanlanmış bildirim kurar.
  ///
  /// Bildirim içeriği:
  /// "Spotify aboneliğiniz 3 gün sonra yenilenecek!"
  ///
  /// Hesaplanan bildirim tarihi geçmişte kalıyorsa bildirim kurulmaz.
  Future<void> scheduleSubscriptionReminder(Subscription sub) async {
    try {
      if (!_isInitialized) await initialize();

      // 3 gün önce, sabah 09:00
      final reminderDay = sub.nextBillingDate.subtract(
        const Duration(days: 3),
      );
      final reminderTime = DateTime(
        reminderDay.year,
        reminderDay.month,
        reminderDay.day,
        9, // 09:00
      );

      if (reminderTime.isBefore(DateTime.now())) {
        debugPrint(
          '[NotificationService] Hatırlatma zamanı geçmiş: '
          '$reminderTime. Atlanıyor.',
        );
        return;
      }

      final notificationId = sub.id + 1000;
      await _plugin.cancel(id: notificationId);

      final scheduledDate = tz.TZDateTime.from(reminderTime, tz.local);

      await _plugin.zonedSchedule(
        id: notificationId,
        title: '⏰ ${sub.name} Hatırlatıcısı',
        body: '${sub.name} aboneliğiniz 3 gün sonra yenilenecek!',
        scheduledDate: scheduledDate,
        notificationDetails: _buildNotificationDetails(),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'subscription_${sub.id}',
      );

      debugPrint(
        '[NotificationService] Abonelik hatırlatıcısı planlandı: '
        '"${sub.name}" → $scheduledDate',
      );
    } catch (e, stack) {
      debugPrint('[NotificationService] Abonelik bildirimi hatası: $e');
      debugPrint('[NotificationService] Stack: $stack');
    }
  }

  /// Bir aboneliğin zamanlanmış bildirimini iptal eder.
  Future<void> cancelSubscriptionReminder(int subscriptionId) async {
    try {
      await _plugin.cancel(id: subscriptionId + 1000);
      debugPrint(
        '[NotificationService] Abonelik bildirimi iptal edildi: #$subscriptionId',
      );
    } catch (e) {
      debugPrint('[NotificationService] Bildirim iptali hatası: $e');
    }
  }

  // -------------------------------------------------------------------------
  // Garanti Bitiş Hatırlatıcısı
  // -------------------------------------------------------------------------

  /// Bir varlığın garanti bitiş tarihinden **1 ay önce sabah 10:00'da**
  /// bildirim planlar.
  ///
  /// Bildirim içeriği:
  /// "MacBook Pro garantisi 1 ay içinde sona eriyor!"
  ///
  /// Hesaplanan bildirim tarihi geçmişte kalıyorsa bildirim kurulmaz.
  Future<void> scheduleAssetWarrantyReminder(Asset asset) async {
    try {
      if (!_isInitialized) await initialize();

      // 1 ay önce, sabah 10:00
      final reminderDay = DateTime(
        asset.warrantyEndDate.year,
        asset.warrantyEndDate.month - 1,
        asset.warrantyEndDate.day,
      );
      final reminderTime = DateTime(
        reminderDay.year,
        reminderDay.month,
        reminderDay.day,
        10, // 10:00
      );

      if (reminderTime.isBefore(DateTime.now())) {
        debugPrint(
          '[NotificationService] Garanti hatırlatma zamanı geçmiş: '
          '$reminderTime. Atlanıyor.',
        );
        return;
      }

      final notificationId = asset.id + 2000;
      await _plugin.cancel(id: notificationId);

      final scheduledDate = tz.TZDateTime.from(reminderTime, tz.local);

      await _plugin.zonedSchedule(
        id: notificationId,
        title: '🛡️ ${asset.itemName} Garanti Uyarısı',
        body: '${asset.itemName} garantisi 1 ay içinde sona eriyor! '
            'Gerekli işlemlerinizi yapmayı unutmayın.',
        scheduledDate: scheduledDate,
        notificationDetails: _buildNotificationDetails(),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'warranty_${asset.id}',
      );

      debugPrint(
        '[NotificationService] Garanti hatırlatıcısı planlandı: '
        '"${asset.itemName}" → $scheduledDate (1 ay önce)',
      );
    } catch (e, stack) {
      debugPrint('[NotificationService] Garanti bildirimi hatası: $e');
      debugPrint('[NotificationService] Stack: $stack');
    }
  }

  /// Bir varlığın garanti bildirimini iptal eder.
  Future<void> cancelWarrantyReminder(int assetId) async {
    try {
      await _plugin.cancel(id: assetId + 2000);
      debugPrint(
        '[NotificationService] Garanti bildirimi iptal edildi: #$assetId',
      );
    } catch (e) {
      debugPrint('[NotificationService] Bildirim iptali hatası: $e');
    }
  }

  // -------------------------------------------------------------------------
  // Anlık Bildirim (Test / Debug)
  // -------------------------------------------------------------------------

  /// Anında bir test bildirimi gösterir.
  Future<void> showInstantNotification({
    required String title,
    required String body,
  }) async {
    try {
      if (!_isInitialized) await initialize();

      await _plugin.show(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: title,
        body: body,
        notificationDetails: _buildNotificationDetails(),
      );
    } catch (e) {
      debugPrint('[NotificationService] Anlık bildirim hatası: $e');
    }
  }

  // -------------------------------------------------------------------------
  // Tüm Bildirimleri İptal
  // -------------------------------------------------------------------------

  /// Tüm zamanlanmış ve bekleyen bildirimleri iptal eder.
  Future<void> cancelAll() async {
    try {
      await _plugin.cancelAll();
      debugPrint('[NotificationService] Tüm bildirimler iptal edildi.');
    } catch (e) {
      debugPrint('[NotificationService] Toplu iptal hatası: $e');
    }
  }

  // -------------------------------------------------------------------------
  // Dahili Yardımcılar
  // -------------------------------------------------------------------------

  NotificationDetails _buildNotificationDetails() {
    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      styleInformation: BigTextStyleInformation(''),
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    return const NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
      macOS: iosDetails,
    );
  }
}
