import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';

import 'package:due_day/core/theme/app_theme.dart';
import 'package:due_day/core/services/service_providers.dart';
import 'package:due_day/core/services/parsed_invoice.dart';
import 'package:due_day/features/assets/data/asset.dart';
import 'package:due_day/features/assets/presentation/asset_providers.dart';
import 'package:due_day/presentation/widgets/custom_card.dart';
import 'package:due_day/presentation/widgets/empty_state.dart';
import 'package:due_day/presentation/screens/validation_screen.dart';

/// Fatura ve Garantiler ekranı.
///
/// Tüm fiziksel varlıkları ve faturaları listeler.
/// Her kartta ürün adı, firma, kalan garanti süresi
/// (renk kodlu) yer alır.
class AssetsPage extends ConsumerWidget {
  const AssetsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final assetsAsync = ref.watch(assetListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fatura ve Garantiler'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddAssetMenu(context, ref),
        icon: const Icon(Icons.add_box_rounded),
        label: const Text('Yeni Ekle'),
      ),
      body: assetsAsync.when(
        data: (assets) {
          if (assets.isEmpty) {
            return EmptyState(
              icon: Icons.inventory_2_outlined,
              message: 'Henüz varlık veya fatura eklenmedi',
              subtitle:
                  'PDF yükleyerek faturalarını tara ve\ngaranti sürelerini takip etmeye başla!',
              actionLabel: 'PDF Yükle',
              onAction: () => _pickAndProcessPdf(context, ref),
            );
          }

          // Aktif garantiler üstte, süre dolmuşlar altta
          final sorted = List<Asset>.from(assets)
            ..sort((a, b) {
              final aExpired = a.warrantyEndDate.isBefore(DateTime.now());
              final bExpired = b.warrantyEndDate.isBefore(DateTime.now());
              if (aExpired != bExpired) return aExpired ? 1 : -1;
              return a.warrantyEndDate.compareTo(b.warrantyEndDate);
            });

          return ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            itemCount: sorted.length,
            itemBuilder: (context, index) {
              return _buildAssetTile(context, ref, sorted[index]);
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Hata: $e')),
      ),
    );
  }

  Widget _buildAssetTile(BuildContext context, WidgetRef ref, Asset asset) {
    final remaining =
        asset.warrantyEndDate.difference(DateTime.now()).inDays;
    final isExpired = remaining <= 0;
    final color = AppTheme.warrantyColor(remaining);
    final warrantyLabel = AppTheme.warrantyLabel(remaining);
    final purchaseDate =
        DateFormat('dd MMM yyyy', 'tr_TR').format(asset.purchaseDate);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Dismissible(
        key: ValueKey(asset.id),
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
          accentColor: color,
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              isExpired
                  ? Icons.gpp_bad_rounded
                  : Icons.verified_user_rounded,
              color: color,
              size: 24,
            ),
          ),
          title: asset.itemName,
          subtitle: '${asset.companyVendor} · $purchaseDate'
              '${asset.userCustomNote != null ? "\n📝 ${asset.userCustomNote}" : ""}',
          trailing: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${asset.price.toStringAsFixed(0)} ${asset.currency}',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  warrantyLabel,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndProcessPdf(
      BuildContext context, WidgetRef ref) async {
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
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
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
        _showParseErrorDialog(
          context,
          result.files.single.name,
          filePath,
        );
        return;
      }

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

      _showParseErrorDialog(
        context,
        result.files.single.name,
        filePath,
      );
    }
  }

  /// PDF okunamadığında premium hata dialog'u gösterir.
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
            color: Theme.of(ctx)
                .colorScheme
                .errorContainer
                .withValues(alpha: 0.6),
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

  void _showAddAssetMenu(BuildContext context, WidgetRef ref) {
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
                    _pickAndProcessPdf(context, ref);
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
}
