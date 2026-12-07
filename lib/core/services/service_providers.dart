import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'export_service.dart';
import 'invoice_parser_service.dart';
import 'notification_service.dart';
import 'secure_storage_service.dart';
import 'share_intent_service.dart';

// ---------------------------------------------------------------------------
// Invoice Parser Service Provider
// ---------------------------------------------------------------------------

/// [InvoiceParserService]'i uygulama genelinde erişilebilir kılan provider.
///
/// Kullanım:
/// ```dart
/// final parser = ref.read(invoiceParserServiceProvider);
/// final result = await parser.processInvoice(filePath);
/// ```
final invoiceParserServiceProvider = Provider<InvoiceParserService>((ref) {
  return InvoiceParserService();
});

// ---------------------------------------------------------------------------
// Notification Service Provider
// ---------------------------------------------------------------------------

/// [NotificationService]'i uygulama genelinde erişilebilir kılan provider.
///
/// Servis singleton olarak yaşar — bir kez başlatıldıktan sonra
/// her yerden aynı instance kullanılır.
///
/// Kullanım:
/// ```dart
/// final notifier = ref.read(notificationServiceProvider);
/// await notifier.scheduleSubscriptionReminder(...);
/// ```
final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

// ---------------------------------------------------------------------------
// Share Intent Service Provider
// ---------------------------------------------------------------------------

/// [ShareIntentService]'i uygulama genelinde erişilebilir kılan provider.
///
/// `main()` içinde override edilerek başlatılmış servis enjekte edilir.
///
/// Kullanım:
/// ```dart
/// final shareService = ref.read(shareIntentServiceProvider);
/// ```
final shareIntentServiceProvider = Provider<ShareIntentService>((ref) {
  throw UnimplementedError(
    'shareIntentServiceProvider henüz başlatılmadı. '
    'main() içinde override edilmelidir.',
  );
});

// ---------------------------------------------------------------------------
// Export Service Provider
// ---------------------------------------------------------------------------

/// [ExportService]'i uygulama genelinde erişilebilir kılan provider.
///
/// CSV veya XML formatında veri dışa aktarımı ve paylaşım
/// işlemleri bu servis üzerinden tetiklenir.
///
/// Kullanım:
/// ```dart
/// final exportService = ref.read(exportServiceProvider);
/// await exportService.exportAndShare(assets, subs, ExportFormat.csv);
/// ```
final exportServiceProvider = Provider<ExportService>((ref) {
  return ExportService();
});

// ---------------------------------------------------------------------------
// Secure Storage Service Provider
// ---------------------------------------------------------------------------

/// [SecureStorageService]'i uygulama genelinde erişilebilir kılan provider.
///
/// JWT token'ın güvenli depolanması, okunması ve silinmesi
/// bu provider üzerinden yapılır.
///
/// Kullanım:
/// ```dart
/// final storage = ref.read(secureStorageServiceProvider);
/// await storage.saveToken(token);
/// ```
final secureStorageServiceProvider = Provider<SecureStorageService>((ref) {
  return SecureStorageService();
});
