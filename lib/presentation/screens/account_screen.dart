import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:due_day/core/services/export_service.dart';
import 'package:due_day/core/services/service_providers.dart';
import 'package:due_day/data/repositories/user_repository.dart';
import 'package:due_day/features/assets/data/asset.dart';
import 'package:due_day/features/assets/presentation/asset_providers.dart';
import 'package:due_day/features/subscriptions/data/subscription.dart';
import 'package:due_day/features/subscriptions/presentation/subscription_providers.dart';
import 'package:due_day/presentation/providers/auth_provider.dart';
import 'package:due_day/presentation/providers/notification_settings_provider.dart';
import 'package:due_day/presentation/providers/profile_provider.dart';
import 'package:due_day/presentation/providers/sync_provider.dart';

// ---------------------------------------------------------------------------
// Hesap / Profil Ekranı
// ---------------------------------------------------------------------------

/// Giriş yapmış kullanıcının profil bilgilerini gösteren ve
/// çıkış yapma aksiyonunu barındıran premium hesap ekranı.
///
/// **Özellikler:**
/// - Kullanıcı bilgileri (isim, e-posta, üyelik tarihi) kartı
/// - Veriler yüklenirken custom shimmer efekti
/// - Kırmızı renkli "Çıkış Yap" butonu + onay dialogu
/// - Çıkış sonrası AuthGate üzerinden Login ekranına animasyonlu geçiş
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(profileProvider);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final syncState = ref.watch(syncProvider);

    // Senkronizasyon durum değişikliklerini dinle ve SnackBar göster
    ref.listen<SyncState>(syncProvider, (previous, next) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);

      if (next is SyncSuccess) {
        final result = next.result;
        String message = 'Verileriniz başarıyla yedeklendi!';
        if (result.hasErrors) {
          message += ' (${result.errors.length} kayıt atlandı)';
        }
        messenger.showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.cloud_done_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text(message)),
              ],
            ),
            backgroundColor: const Color(0xFF2E7D32),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            duration: const Duration(seconds: 3),
          ),
        );
      } else if (next is SyncError) {
        messenger.showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.cloud_off_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text(next.message)),
              ],
            ),
            backgroundColor: const Color(0xFFC62828),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            duration: const Duration(seconds: 4),
            showCloseIcon: true,
            closeIconColor: Colors.white,
          ),
        );
      }
    });

    return Scaffold(
      appBar: AppBar(title: const Text('Hesabım')),
      body: RefreshIndicator(
        onRefresh: () async {
          await ref.read(profileProvider.notifier).refresh();
        },
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          children: [
            // ===============================================================
            // Profil Kartı
            // ===============================================================
            profileAsync.when(
              data: (profile) => _ProfileCard(profile: profile),
              loading: () => const _ShimmerProfileCard(),
              error: (error, _) => _ErrorCard(
                message: error.toString().replaceFirst('Exception: ', ''),
                onRetry: () {
                  ref.read(profileProvider.notifier).refresh();
                },
              ),
            ),

            const SizedBox(height: 24),

            // ===============================================================
            // Hesap Bilgileri Bölümü
            // ===============================================================
            profileAsync.when(
              data: (profile) => _AccountInfoSection(profile: profile),
              loading: () => const _ShimmerInfoSection(),
              error: (_, _) => const SizedBox.shrink(),
            ),

            const SizedBox(height: 32),

            // ===============================================================
            // Yedekleme Bölümü
            // ===============================================================
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: colorScheme.primary.withValues(alpha: 0.15),
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.cloud_upload_outlined,
                    size: 36,
                    color: colorScheme.primary.withValues(alpha: 0.7),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Bilgilerinizi yedeklemek ister misiniz?',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Verilerinizi buluta kaydederek güvende tutun.',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.tonalIcon(
                      onPressed: syncState is SyncLoading
                          ? null
                          : () {
                              ref.read(syncProvider.notifier).syncAll();
                            },
                      icon: syncState is SyncLoading
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colorScheme.primary,
                              ),
                            )
                          : const Icon(Icons.backup_rounded, size: 20),
                      label: Text(
                        syncState is SyncLoading
                            ? 'Yedekleniyor…'
                            : 'Verilerimi Yedekle',
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ===============================================================
            // Ayarlar Bölümü (Bildirim + Dışa Aktar)
            // ===============================================================
            _buildSettingsSection(context, colorScheme, textTheme),

            const SizedBox(height: 24),

            // ===============================================================
            // Uygulama Bilgisi
            // ===============================================================
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.3,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [colorScheme.primary, colorScheme.tertiary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.event_available_rounded,
                      size: 22,
                      color: colorScheme.onPrimary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'DueDay',
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Varlık ve Abonelik Yöneticisi · v1.0.0',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 32),

            // ===============================================================
            // Çıkış Yap Butonu
            // ===============================================================
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton.icon(
                onPressed: () => _showLogoutDialog(context, ref),
                icon: const Icon(Icons.logout_rounded, size: 20),
                label: Text(
                  'Çıkış Yap',
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.error,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colorScheme.error,
                  side: BorderSide(
                    color: colorScheme.error.withValues(alpha: 0.5),
                    width: 1.5,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 16),

            // ===============================================================
            // Hesabımı Sil Butonu
            // ===============================================================
            SizedBox(
              width: double.infinity,
              height: 48,
              child: TextButton.icon(
                onPressed: () => _showDeleteAccountDialog(context, ref),
                icon: Icon(
                  Icons.delete_forever_rounded,
                  size: 20,
                  color: colorScheme.error.withValues(alpha: 0.7),
                ),
                label: Text(
                  'Hesabımı Sil',
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: colorScheme.error.withValues(alpha: 0.7),
                  ),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: colorScheme.error,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // Çıkış Onay Dialogu
  // =========================================================================

  /// Kullanıcıya çıkış yapma onayı sorar.
  void _showLogoutDialog(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colorScheme.errorContainer.withValues(alpha: 0.6),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.logout_rounded, color: colorScheme.error, size: 28),
        ),
        title: const Text('Çıkış Yap'),
        content: const Text(
          'Çıkış yapmak istediğinize emin misiniz?\n\n'
          'Tekrar giriş yapmanız gerekecektir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              ref.read(authStateProvider.notifier).logout();
            },
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            child: const Text('Çıkış Yap'),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // Hesap Silme Onay Dialogu
  // =========================================================================

  /// Kullanıcıya hesap silme onayı sorar.
  ///
  /// Onaylanırsa:
  /// 1. Backend'den hesap silinir
  /// 2. JWT token cihazdan kaldırılır
  /// 3. Isar temizlenir
  /// 4. AuthGate login ekranını gösterir
  void _showDeleteAccountDialog(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _DeleteAccountDialog(
        colorScheme: colorScheme,
        onConfirm: () async {
          Navigator.of(ctx).pop(); // Dialogu kapat
          await ref.read(authStateProvider.notifier).deleteAccount();
          // AuthGate state değişikliğini dinleyerek
          // otomatik olarak Login ekranını gösterecek.
        },
      ),
    );
  }

  // =========================================================================
  // Ayarlar Bölümü (Bildirim + Dışa Aktar)
  // =========================================================================

  /// Bildirim ve Dışa Aktarma ayarlarını gösteren premium kart grubu.
  Widget _buildSettingsSection(
    BuildContext context,
    ColorScheme colorScheme,
    TextTheme textTheme,
  ) {
    final notifSettingsAsync = ref.watch(notificationSettingsProvider);
    final isNotifEnabled = notifSettingsAsync.valueOrNull ?? true;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        children: [
          // ----- Bildirim Ayarları -----
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _showNotificationSettingsSheet(context),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            colorScheme.primary.withValues(alpha: 0.15),
                            colorScheme.tertiary.withValues(alpha: 0.15),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        Icons.notifications_active_rounded,
                        size: 22,
                        color: isNotifEnabled
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Bildirim Ayarları',
                            style: textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isNotifEnabled
                                ? 'Hatırlatıcılar aktif'
                                : 'Hatırlatıcılar kapalı',
                            style: textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Durum göstergesi
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isNotifEnabled
                            ? const Color(0xFF2E7D32).withValues(alpha: 0.12)
                            : colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        isNotifEnabled ? 'Açık' : 'Kapalı',
                        style: textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: isNotifEnabled
                              ? const Color(0xFF2E7D32)
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),

          Divider(
            height: 1,
            indent: 56,
            color: colorScheme.outlineVariant.withValues(alpha: 0.3),
          ),

          // ----- Verilerimi Dışa Aktar -----
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _showExportSheet(context),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            colorScheme.tertiary.withValues(alpha: 0.15),
                            colorScheme.secondary.withValues(alpha: 0.15),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        Icons.file_download_outlined,
                        size: 22,
                        color: colorScheme.tertiary,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Verilerimi Dışa Aktar',
                            style: textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'CSV veya XML olarak paylaş',
                            style: textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // Bildirim Ayarları BottomSheet
  // =========================================================================

  /// Bildirim tercihini değiştirmek için premium BottomSheet açar.
  void _showNotificationSettingsSheet(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Consumer(
          builder: (ctx, innerRef, _) {
            final isEnabled =
                innerRef.watch(notificationSettingsProvider).valueOrNull ??
                    true;

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 20,
                  horizontal: 8,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Handle bar
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Başlık
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer
                                .withValues(alpha: 0.6),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.notifications_active_rounded,
                            color: colorScheme.primary,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Bildirim Ayarları',
                          style:
                              Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        isEnabled
                            ? 'Abonelik yenileme ve garanti bitiş hatırlatıcıları aktif.'
                            : 'Hatırlatıcılar kapalı. Açarak bildirimleri yeniden alabilirsiniz.',
                        style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Bildirimlere İzin Ver
                    ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2E7D32).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.notifications_active_rounded,
                          color: Color(0xFF2E7D32),
                        ),
                      ),
                      title: const Text('Bildirimlere İzin Ver'),
                      subtitle: const Text(
                        'Hatırlatıcıları aç ve izin iste',
                      ),
                      trailing: isEnabled
                          ? Icon(
                              Icons.check_circle_rounded,
                              color: const Color(0xFF2E7D32),
                              size: 22,
                            )
                          : null,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      selected: isEnabled,
                      onTap: isEnabled
                          ? null
                          : () async {
                              await innerRef
                                  .read(
                                      notificationSettingsProvider.notifier)
                                  .enable();
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: const Row(
                                      children: [
                                        Icon(
                                          Icons.notifications_active_rounded,
                                          color: Colors.white,
                                          size: 20,
                                        ),
                                        SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'Bildirimler açıldı',
                                          ),
                                        ),
                                      ],
                                    ),
                                    backgroundColor: const Color(0xFF2E7D32),
                                    behavior: SnackBarBehavior.floating,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    margin: const EdgeInsets.fromLTRB(
                                      16,
                                      0,
                                      16,
                                      16,
                                    ),
                                  ),
                                );
                              }
                            },
                    ),
                    const SizedBox(height: 8),

                    // Bildirimleri Kapat
                    ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer
                              .withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.notifications_off_rounded,
                          color: colorScheme.error,
                        ),
                      ),
                      title: const Text('Bildirimleri Kapat'),
                      subtitle: const Text(
                        'Tüm hatırlatıcıları iptal et',
                      ),
                      trailing: !isEnabled
                          ? Icon(
                              Icons.check_circle_rounded,
                              color: colorScheme.error,
                              size: 22,
                            )
                          : null,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      selected: !isEnabled,
                      onTap: !isEnabled
                          ? null
                          : () async {
                              await innerRef
                                  .read(
                                      notificationSettingsProvider.notifier)
                                  .disable();
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Row(
                                      children: [
                                        Icon(
                                          Icons.notifications_off_rounded,
                                          color: Colors.white,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 10),
                                        const Expanded(
                                          child: Text(
                                            'Bildirimler kapatıldı',
                                          ),
                                        ),
                                      ],
                                    ),
                                    backgroundColor: colorScheme.error,
                                    behavior: SnackBarBehavior.floating,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    margin: const EdgeInsets.fromLTRB(
                                      16,
                                      0,
                                      16,
                                      16,
                                    ),
                                  ),
                                );
                              }
                            },
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // =========================================================================
  // Dışa Aktarım (Export) BottomSheet
  // =========================================================================

  /// Format seçimi için premium BottomSheet açar.
  void _showExportSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final colorScheme = Theme.of(ctx).colorScheme;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle bar
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),

                // Başlık
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colorScheme.tertiaryContainer
                            .withValues(alpha: 0.6),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.file_download_outlined,
                        color: colorScheme.tertiary,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Verileri Dışa Aktar',
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Tüm varlık ve abonelik verilerini dışa aktarın',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 20),

                // CSV seçeneği
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.table_chart_rounded,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                  title: const Text('CSV olarak aktar'),
                  subtitle: const Text(
                    'Excel ve tablolarda kullanıma hazır',
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _performExport(context, ExportFormat.csv);
                  },
                ),
                const SizedBox(height: 8),

                // XML seçeneği
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.tertiaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.code_rounded,
                      color: colorScheme.onTertiaryContainer,
                    ),
                  ),
                  title: const Text('XML olarak aktar'),
                  subtitle: const Text(
                    'ERP / Odoo entegrasyonuna uygun',
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _performExport(context, ExportFormat.xml);
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Seçilen [format] ile dışa aktarımı asenkron olarak gerçekleştirir.
  Future<void> _performExport(
    BuildContext context,
    ExportFormat format,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final formatLabel = format == ExportFormat.csv ? 'CSV' : 'XML';
    final errorColor = Theme.of(context).colorScheme.error;

    // İşlem başladığını bildir
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Text('$formatLabel dosyası hazırlanıyor…'),
          ],
        ),
        duration: const Duration(seconds: 10),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
    );

    try {
      // Güncel verileri AsyncValue üzerinden güvenli şekilde çek
      final assetsAsync = ref.read(assetListProvider);
      final subsAsync = ref.read(subscriptionListProvider);

      final assets = assetsAsync.valueOrNull ?? <Asset>[];
      final subs = subsAsync.valueOrNull ?? <Subscription>[];

      // Export servisini çağır
      final exportService = ref.read(exportServiceProvider);
      await exportService.exportAndShare(assets, subs, format);

      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Veriler başarıyla dışarı aktarıldı ($formatLabel)',
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF2E7D32),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          showCloseIcon: true,
          closeIconColor: Colors.white,
        ),
      );
    } catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.error_outline_rounded, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Dışa aktarım sırasında bir sorun oluştu. Lütfen tekrar deneyin.',
                ),
              ),
            ],
          ),
          backgroundColor: errorColor,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          showCloseIcon: true,
          closeIconColor: Colors.white,
        ),
      );
    }
  }
}

// =============================================================================
// Profil Kartı (Data Loaded)
// =============================================================================

/// Kullanıcı profil bilgilerini premium bir kart içinde gösteren widget.
class _ProfileCard extends StatelessWidget {
  final UserProfile profile;

  const _ProfileCard({required this.profile});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    // İsmin baş harflerini al (avatar için)
    final initials = profile.fullName
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colorScheme.primaryContainer.withValues(alpha: 0.6),
            colorScheme.tertiaryContainer.withValues(alpha: 0.4),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        children: [
          // Avatar
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [colorScheme.primary, colorScheme.tertiary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: colorScheme.primary.withValues(alpha: 0.3),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Center(
              child: Text(
                initials,
                style: textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onPrimary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // İsim
          Text(
            profile.fullName,
            style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),

          // E-posta
          Text(
            profile.email,
            style: textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Hesap Bilgileri Bölümü
// =============================================================================

/// Üyelik tarihi gibi ek hesap bilgilerini listeleyen bölüm.
class _AccountInfoSection extends StatelessWidget {
  final UserProfile profile;

  const _AccountInfoSection({required this.profile});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    // Üyelik tarihini "Temmuz 2026" formatında göster
    final memberSince = DateFormat(
      'MMMM yyyy',
      'tr_TR',
    ).format(profile.createdAt);

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        children: [
          _InfoTile(
            icon: Icons.person_outline_rounded,
            label: 'Ad Soyad',
            value: profile.fullName,
            colorScheme: colorScheme,
            textTheme: textTheme,
          ),
          Divider(
            height: 1,
            indent: 56,
            color: colorScheme.outlineVariant.withValues(alpha: 0.3),
          ),
          _InfoTile(
            icon: Icons.email_outlined,
            label: 'E-posta',
            value: profile.email,
            colorScheme: colorScheme,
            textTheme: textTheme,
          ),
          Divider(
            height: 1,
            indent: 56,
            color: colorScheme.outlineVariant.withValues(alpha: 0.3),
          ),
          _InfoTile(
            icon: Icons.calendar_month_outlined,
            label: 'Üyelik Tarihi',
            value: memberSince,
            colorScheme: colorScheme,
            textTheme: textTheme,
          ),
        ],
      ),
    );
  }
}

/// Tek bir bilgi satırı (ikon + etiket + değer).
class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final ColorScheme colorScheme;
  final TextTheme textTheme;

  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.colorScheme,
    required this.textTheme,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: colorScheme.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Hata Kartı
// =============================================================================

/// Profil yüklenirken hata oluştuğunda gösterilen kart.
class _ErrorCard extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorCard({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colorScheme.error.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          Icon(
            Icons.cloud_off_rounded,
            size: 48,
            color: colorScheme.error.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 12),
          Text(
            'Profil yüklenemedi',
            style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Tekrar Dene'),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Shimmer Efektleri (Custom — Ekstra paket gerektirmez)
// =============================================================================

/// Profil kartı için shimmer placeholder.
class _ShimmerProfileCard extends StatefulWidget {
  const _ShimmerProfileCard();

  @override
  State<_ShimmerProfileCard> createState() => _ShimmerProfileCardState();
}

class _ShimmerProfileCardState extends State<_ShimmerProfileCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
    _animation = Tween<double>(begin: -2, end: 2).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return ShaderMask(
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment(_animation.value - 1, 0),
              end: Alignment(_animation.value + 1, 0),
              colors: [
                colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                colorScheme.surfaceContainerHighest.withValues(alpha: 0.8),
                colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
              ],
              stops: const [0.0, 0.5, 1.0],
            ).createShader(bounds);
          },
          blendMode: BlendMode.srcIn,
          child: child!,
        );
      },
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            // Avatar placeholder
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(height: 16),
            // İsim placeholder
            Container(
              width: 160,
              height: 22,
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            const SizedBox(height: 8),
            // E-posta placeholder
            Container(
              width: 200,
              height: 16,
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hesap bilgileri bölümü için shimmer placeholder.
class _ShimmerInfoSection extends StatefulWidget {
  const _ShimmerInfoSection();

  @override
  State<_ShimmerInfoSection> createState() => _ShimmerInfoSectionState();
}

class _ShimmerInfoSectionState extends State<_ShimmerInfoSection>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
    _animation = Tween<double>(begin: -2, end: 2).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return ShaderMask(
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment(_animation.value - 1, 0),
              end: Alignment(_animation.value + 1, 0),
              colors: [
                colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                colorScheme.surfaceContainerHighest.withValues(alpha: 0.8),
                colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
              ],
              stops: const [0.0, 0.5, 1.0],
            ).createShader(bounds);
          },
          blendMode: BlendMode.srcIn,
          child: child!,
        );
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: List.generate(3, (index) {
            return Padding(
              padding: EdgeInsets.only(bottom: index < 2 ? 16 : 0),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 80,
                          height: 12,
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: 150,
                          height: 16,
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }
}

// =============================================================================
// Hesap Silme Onay Dialogu
// =============================================================================

/// Hesap silme onay dialogu.
///
/// Loading durumunu kendi içinde yönetir (StatefulWidget).
/// Onaylandığında [onConfirm] callback'ini çağırır.
class _DeleteAccountDialog extends StatefulWidget {
  final ColorScheme colorScheme;
  final Future<void> Function() onConfirm;

  const _DeleteAccountDialog({
    required this.colorScheme,
    required this.onConfirm,
  });

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  bool _isDeleting = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: widget.colorScheme.errorContainer.withValues(alpha: 0.6),
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.delete_forever_rounded,
          color: widget.colorScheme.error,
          size: 28,
        ),
      ),
      title: const Text('Hesabımı Sil'),
      content: const Text(
        'Hesabınızı silmek istediğinize emin misiniz?\n\n'
        'Bu işlem geri alınamaz ve tüm verileriniz '
        'kalıcı olarak silinir.',
      ),
      actions: [
        TextButton(
          onPressed: _isDeleting ? null : () => Navigator.of(context).pop(),
          child: const Text('İptal'),
        ),
        FilledButton(
          onPressed: _isDeleting
              ? null
              : () async {
                  setState(() => _isDeleting = true);
                  await widget.onConfirm();
                },
          style: FilledButton.styleFrom(
            backgroundColor: widget.colorScheme.error,
            foregroundColor: widget.colorScheme.onError,
          ),
          child: _isDeleting
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: widget.colorScheme.onError,
                  ),
                )
              : const Text('Hesabımı Sil'),
        ),
      ],
    );
  }
}
