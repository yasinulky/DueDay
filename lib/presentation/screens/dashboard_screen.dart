import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../core/services/service_providers.dart';
import '../../core/services/parsed_invoice.dart';
import '../../features/subscriptions/data/subscription.dart';
import '../../features/subscriptions/presentation/subscription_providers.dart';
import '../../features/assets/data/asset.dart';
import '../../features/assets/presentation/asset_providers.dart';
import '../widgets/summary_banner.dart';
import '../widgets/section_header.dart';
import '../widgets/custom_card.dart';
import '../widgets/subscription_icon.dart';
import '../widgets/empty_state.dart';
import '../widgets/expandable_fab.dart';
import 'add_subscription_sheet.dart';
import 'validation_screen.dart';

/// Ana Sayfa (Dashboard) ekranı.
///
/// - Üstte aylık toplam gider özeti
/// - Yaklaşan abonelikler listesi
/// - Yaklaşan garanti bitişleri listesi
/// - Genişletilebilir FAB (PDF yükle + abonelik ekle)
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    final totalCostAsync = ref.watch(totalMonthlyCostProvider);
    final subscriptionsAsync = ref.watch(subscriptionListProvider);
    final expiringAssetsAsync = ref.watch(expiringWarrantiesProvider(90));

    return Scaffold(
      appBar: AppBar(
        title: const Text('DueDay'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(subscriptionListProvider);
          ref.invalidate(totalMonthlyCostProvider);
          ref.invalidate(expiringWarrantiesProvider(90));
        },
        child: ListView(
          children: [
            // --------------- ÖZET BANNER ---------------
            totalCostAsync.when(
              data: (totalCost) => SummaryBanner(
                title: 'Bu ayki aktif abonelik giderin',
                amount: '${totalCost.toStringAsFixed(2)} ₺',
                subtitle: 'Aylık toplam tahmini tutar',
              ),
              loading: () => const SummaryBanner(
                title: 'Bu ayki aktif abonelik giderin',
                amount: '...',
                subtitle: 'Hesaplanıyor',
              ),
              error: (_, _) => const SummaryBanner(
                title: 'Bu ayki aktif abonelik giderin',
                amount: '—',
                subtitle: 'Hesaplanamadı',
              ),
            ),

            // --------------- YAKLAŞAN ABONELİKLER ---------------
            SectionHeader(
              title: 'Yaklaşan Ödemeler',
              icon: Icons.schedule_rounded,
              actionLabel: 'Tümü',
              onActionTap: () {
                // Abonelikler sekmesine geç — parent MainShell'e erişmek lazım
                // Basit yaklaşım: DefaultTabController veya callback
              },
            ),
            subscriptionsAsync.when(
              data: (subscriptions) {
                final activeUpcoming =
                    subscriptions.where((s) => s.isActive).toList()..sort(
                      (a, b) => a.nextBillingDate.compareTo(b.nextBillingDate),
                    );
                final upcoming = activeUpcoming.take(3).toList();

                if (upcoming.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: EmptyState(
                      icon: Icons.subscriptions_outlined,
                      message: 'Henüz abonelik eklenmedi',
                      subtitle:
                          'Sağ alttaki butondan ilk aboneliğini ekleyerek\naylık giderlerini takip etmeye başla!',
                    ),
                  );
                }

                return Column(
                  children: upcoming
                      .map((s) => _buildSubscriptionCard(context, s))
                      .toList(),
                );
              },
              loading: () => const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Hata: $e'),
              ),
            ),

            // --------------- YAKLAŞAN GARANTİLER ---------------
            SectionHeader(
              title: 'Garantisi Dolmak Üzere',
              icon: Icons.shield_outlined,
              actionLabel: 'Tümü',
              onActionTap: () {},
            ),
            expiringAssetsAsync.when(
              data: (assets) {
                final upcoming = assets.take(3).toList();

                if (upcoming.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: EmptyState(
                      icon: Icons.verified_user_outlined,
                      message: 'Yaklaşan garanti bitişi yok',
                      subtitle:
                          'Fatura yükleyerek varlıklarını ekle,\ngaranti sürelerini takip edelim!',
                    ),
                  );
                }

                return Column(
                  children: upcoming
                      .map((a) => _buildAssetCard(context, a))
                      .toList(),
                );
              },
              loading: () => const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Hata: $e'),
              ),
            ),

            const SizedBox(height: 100), // FAB alanı
          ],
        ),
      ),
      floatingActionButton: ExpandableFab(
        actions: [
          FabAction(
            icon: Icons.add_box_rounded,
            label: 'Varlık / Garanti Ekle',
            onPressed: () => _showAddAssetMenu(context),
          ),
          FabAction(
            icon: Icons.add_card_rounded,
            label: 'Hızlı Abonelik Ekle',
            onPressed: () => _showAddSubscription(context),
          ),
        ],
      ),
    );
  }

  Widget _buildSubscriptionCard(BuildContext context, Subscription sub) {
    final daysUntil = sub.nextBillingDate.difference(DateTime.now()).inDays;
    final dateStr = DateFormat(
      'dd MMM yyyy',
      'tr_TR',
    ).format(sub.nextBillingDate);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Dismissible(
        key: ValueKey('dashboard_sub_${sub.id}'),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 24),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.errorContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(
            Icons.delete_rounded,
            color: Theme.of(context).colorScheme.onErrorContainer,
          ),
        ),
        confirmDismiss: (_) async {
          return await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              icon: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(ctx)
                      .colorScheme
                      .errorContainer
                      .withValues(alpha: 0.6),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.delete_forever_rounded,
                  color: Theme.of(ctx).colorScheme.error,
                  size: 32,
                ),
              ),
              title: const Text('Aboneliği Sil'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${sub.name} aboneliğini silmek istediğine emin misin?',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Bu işlem geri alınamaz.',
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: Theme.of(ctx).colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
              actionsAlignment: MainAxisAlignment.spaceEvenly,
              actions: [
                OutlinedButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('İptal'),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(ctx).colorScheme.error,
                    foregroundColor: Theme.of(ctx).colorScheme.onError,
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.delete_rounded, size: 18),
                  label: const Text('Sil'),
                ),
              ],
            ),
          );
        },
        onDismissed: (_) {
          ref.read(subscriptionListProvider.notifier).deleteSubscription(sub.id);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.check_circle_rounded,
                      color: Colors.white, size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${sub.name} silindi')),
                ],
              ),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            ),
          );
        },
        child: CustomCard(
          leading: SubscriptionIcon(serviceName: sub.name),
          title: sub.name,
          subtitle: daysUntil <= 0
              ? 'Bugün yenileniyor'
              : '$daysUntil gün sonra · $dateStr',
          trailing: Text(
            '${sub.amount.toStringAsFixed(0)} ${sub.currency}',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          accentColor: daysUntil <= 3
              ? AppTheme.warningRed
              : daysUntil <= 7
              ? AppTheme.warningOrange
              : null,
        ),
      ),
    );
  }

  Widget _buildAssetCard(BuildContext context, Asset asset) {
    final remaining = asset.warrantyEndDate.difference(DateTime.now()).inDays;
    final color = AppTheme.warrantyColor(remaining);
    final label = AppTheme.warrantyLabel(remaining);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Dismissible(
        key: ValueKey('dashboard_asset_${asset.id}'),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 24),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.errorContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(
            Icons.delete_rounded,
            color: Theme.of(context).colorScheme.onErrorContainer,
          ),
        ),
        confirmDismiss: (_) async {
          return await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              icon: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(ctx)
                      .colorScheme
                      .errorContainer
                      .withValues(alpha: 0.6),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.delete_forever_rounded,
                  color: Theme.of(ctx).colorScheme.error,
                  size: 32,
                ),
              ),
              title: const Text('Varlığı Sil'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${asset.itemName} varlığını silmek istediğine emin misin?',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Bu işlem geri alınamaz.',
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: Theme.of(ctx).colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
              actionsAlignment: MainAxisAlignment.spaceEvenly,
              actions: [
                OutlinedButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('İptal'),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(ctx).colorScheme.error,
                    foregroundColor: Theme.of(ctx).colorScheme.onError,
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.delete_rounded, size: 18),
                  label: const Text('Sil'),
                ),
              ],
            ),
          );
        },
        onDismissed: (_) {
          ref.read(assetListProvider.notifier).deleteAsset(asset.id);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.check_circle_rounded,
                      color: Colors.white, size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${asset.itemName} silindi')),
                ],
              ),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            ),
          );
        },
        child: CustomCard(
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.shield_rounded, color: color, size: 22),
          ),
          title: asset.itemName,
          subtitle: '${asset.companyVendor} · $label',
          accentColor: color,
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndProcessPdf(BuildContext context) async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );

    if (result == null || result.files.isEmpty) return;
    final filePath = result.files.single.path;
    if (filePath == null) return;

    if (!context.mounted) return;

    // Premium yükleniyor overlay'i göster
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black54,
      builder: (_) => PopScope(
        canPop: false,
        child: Center(
          child: Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 48,
                  height: 48,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Fatura işleniyor…',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Text(
                  'PDF metin çıkarılıyor ve analiz ediliyor',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final parser = ref.read(invoiceParserServiceProvider);
      final parsed = await parser.processInvoice(filePath);

      if (!context.mounted) return;
      Navigator.of(context).pop(); // Loading dialog kapat

      // Dosya bozuksa veya hiç veri çıkarılamadıysa hata dialog'u göster
      if (parsed.rawText.isEmpty && !parsed.hasAnyData) {
        if (!context.mounted) return;
        _showParseErrorDialog(context, result.files.single.name, filePath);
        return;
      }

      // Doğrulama ekranını aç
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ValidationScreen(
            parsedInvoice: parsed,
            pdfFileName: result.files.single.name,
            pdfFilePath: filePath,
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      Navigator.of(context).pop(); // Loading dialog kapat

      _showParseErrorDialog(context, result.files.single.name, filePath);
    }
  }

  /// PDF okunamadığında premium hata dialog'u gösterir.
  ///
  /// Kullanıcıya iki seçenek sunar:
  /// 1. İptal — ana ekrana döner
  /// 2. Manuel Gir — boş ParsedInvoice ile ValidationScreen açılır
  void _showParseErrorDialog(
    BuildContext context,
    String fileName,
    String filePath,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(
              ctx,
            ).colorScheme.errorContainer.withValues(alpha: 0.6),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.warning_amber_rounded,
            color: Theme.of(ctx).colorScheme.error,
            size: 32,
          ),
        ),
        title: const Text('Fatura Okunamadı'),
        content: const Text(
          'Bu PDF dosyasından metin çıkarılamadı. '
          'Dosya bozuk olabilir veya taranmış (görsel) bir fatura olabilir.\n\n'
          'Bilgileri manuel olarak girmek ister misiniz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ValidationScreen(
                    parsedInvoice: ParsedInvoice.empty(''),
                    pdfFileName: fileName,
                    pdfFilePath: filePath,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.edit_rounded, size: 18),
            label: const Text('Manuel Gir'),
          ),
        ],
      ),
    );
  }

  void _showAddAssetMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Yeni Varlık Ekle',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Theme.of(ctx).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.picture_as_pdf_rounded,
                      color: Theme.of(ctx).colorScheme.onPrimaryContainer,
                    ),
                  ),
                  title: const Text('PDF Fatura Yükle'),
                  subtitle: const Text('Otomatik veri çıkarımı (Önerilen)'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickAndProcessPdf(context);
                  },
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Theme.of(ctx).colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.edit_document,
                      color: Theme.of(ctx).colorScheme.onSecondaryContainer,
                    ),
                  ),
                  title: const Text('Manuel Form ile Ekle'),
                  subtitle: const Text('Faturasız veya manuel giriş'),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const ValidationScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showAddSubscription(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const AddSubscriptionSheet(),
    );
  }

}
