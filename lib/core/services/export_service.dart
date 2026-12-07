import 'dart:io';

import 'package:csv/csv.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:xml/xml.dart';

import '../../features/assets/data/asset.dart';
import '../../features/subscriptions/data/subscription.dart';

/// Dışa aktarım formatı seçenekleri.
enum ExportFormat { csv, xml }

/// Isar veritabanından okunan [Asset] ve [Subscription] verilerini
/// CSV veya XML formatına dönüştürüp cihaz üzerinden paylaşan servis.
///
/// **Kullanım:**
/// ```dart
/// final service = ref.read(exportServiceProvider);
/// await service.exportAndShare(assets, subs, ExportFormat.csv);
/// ```
///
/// - Tarihler ISO 8601 standardında (`yyyy-MM-dd`) formatlanır.
/// - Nullable alanlar (`pdfFilePath`, `userCustomNote`) boş string ile doldurulur.
/// - Dosyalar geçici dizine yazılır, paylaşım tamamlandıktan sonra
///   işletim sistemi tarafından otomatik temizlenir.
class ExportService {
  /// ISO 8601 tarih biçimlendirici — tüm export çıktılarında kullanılır.
  static final DateFormat _isoDate = DateFormat('yyyy-MM-dd');

  // ---------------------------------------------------------------------------
  // CSV Dönüştürme
  // ---------------------------------------------------------------------------

  /// [assets] ve [subs] listelerini tek bir CSV string'e dönüştürür.
  ///
  /// Çıktı iki bölümden oluşur:
  /// 1. **Assets** tablosu — Sütunlar: Item Name, Company/Vendor, Purchase Date,
  ///    Price, Currency, Warranty (Months), Warranty End Date, PDF Path, Notes
  /// 2. **Subscriptions** tablosu — Sütunlar: Name, Amount, Currency,
  ///    Billing Cycle, Next Billing Date, Active
  ///
  /// Bölümler arasında boş satır ve başlık etiketi ile ayrılır.
  String generateCSV(List<Asset> assets, List<Subscription> subs) {
    const converter = CsvEncoder();

    // ---- Assets bölümü ----
    final assetHeaders = [
      'Item Name',
      'Company / Vendor',
      'Purchase Date',
      'Price',
      'Currency',
      'Warranty (Months)',
      'Warranty End Date',
      'PDF Path',
      'Notes',
    ];

    final assetRows = assets.map((a) => [
      a.itemName,
      a.companyVendor,
      _isoDate.format(a.purchaseDate),
      a.price.toStringAsFixed(2),
      a.currency,
      a.warrantyMonths.toString(),
      _isoDate.format(a.warrantyEndDate),
      a.pdfFilePath ?? '',
      a.userCustomNote ?? '',
    ]);

    // ---- Subscriptions bölümü ----
    final subHeaders = [
      'Name',
      'Amount',
      'Currency',
      'Billing Cycle',
      'Next Billing Date',
      'Active',
    ];

    final subRows = subs.map((s) => [
      s.name,
      s.amount.toStringAsFixed(2),
      s.currency,
      s.billingCycle.name, // monthly | yearly
      _isoDate.format(s.nextBillingDate),
      s.isActive ? 'Yes' : 'No',
    ]);

    // İki bölümü birleştir
    final allRows = <List<dynamic>>[
      ['--- ASSETS ---'],
      assetHeaders,
      ...assetRows,
      [], // boş ayırıcı satır
      ['--- SUBSCRIPTIONS ---'],
      subHeaders,
      ...subRows,
    ];

    return converter.convert(allRows);
  }

  // ---------------------------------------------------------------------------
  // XML Dönüştürme
  // ---------------------------------------------------------------------------

  /// [assets] ve [subs] listelerini ERP-uyumlu hiyerarşik bir XML dokümanına
  /// dönüştürür.
  ///
  /// Çıktı yapısı:
  /// ```xml
  /// <?xml version="1.0" encoding="UTF-8"?>
  /// <DueDayExport exportDate="2026-07-02" version="1.0">
  ///   <Assets count="N">
  ///     <Asset id="1">
  ///       <ItemName>Macbook Pro</ItemName>
  ///       ...
  ///     </Asset>
  ///   </Assets>
  ///   <Subscriptions count="N">
  ///     <Subscription id="1">
  ///       <Name>Netflix</Name>
  ///       ...
  ///     </Subscription>
  ///   </Subscriptions>
  /// </DueDayExport>
  /// ```
  String generateXML(List<Asset> assets, List<Subscription> subs) {
    final builder = XmlBuilder();
    builder.processing('xml', 'version="1.0" encoding="UTF-8"');

    builder.element('DueDayExport', nest: () {
      builder.attribute('exportDate', _isoDate.format(DateTime.now()));
      builder.attribute('version', '1.0');

      // ---- Assets ----
      builder.element('Assets', nest: () {
        builder.attribute('count', assets.length.toString());

        for (final a in assets) {
          builder.element('Asset', nest: () {
            builder.attribute('id', a.id.toString());
            builder.element('ItemName', nest: a.itemName);
            builder.element('CompanyVendor', nest: a.companyVendor);
            builder.element(
              'PurchaseDate',
              nest: _isoDate.format(a.purchaseDate),
            );
            builder.element('Price', nest: a.price.toStringAsFixed(2));
            builder.element('Currency', nest: a.currency);
            builder.element(
              'WarrantyMonths',
              nest: a.warrantyMonths.toString(),
            );
            builder.element(
              'WarrantyEndDate',
              nest: _isoDate.format(a.warrantyEndDate),
            );
            builder.element('PdfFilePath', nest: a.pdfFilePath ?? '');
            builder.element('UserNote', nest: a.userCustomNote ?? '');
          });
        }
      });

      // ---- Subscriptions ----
      builder.element('Subscriptions', nest: () {
        builder.attribute('count', subs.length.toString());

        for (final s in subs) {
          builder.element('Subscription', nest: () {
            builder.attribute('id', s.id.toString());
            builder.element('Name', nest: s.name);
            builder.element('Amount', nest: s.amount.toStringAsFixed(2));
            builder.element('Currency', nest: s.currency);
            builder.element('BillingCycle', nest: s.billingCycle.name);
            builder.element(
              'NextBillingDate',
              nest: _isoDate.format(s.nextBillingDate),
            );
            builder.element('IsActive', nest: s.isActive.toString());
          });
        }
      });
    });

    final document = builder.buildDocument();
    return document.toXmlString(pretty: true, indent: '  ');
  }

  // ---------------------------------------------------------------------------
  // Dosya Yönetimi ve Paylaşım
  // ---------------------------------------------------------------------------

  /// [content] string'ini geçici dizine [filename] adıyla kaydeder.
  ///
  /// Dosya zaten mevcutsa üzerine yazar.
  Future<File> _saveToTempFile(String content, String filename) async {
    final tempDir = await getTemporaryDirectory();
    final file = File('${tempDir.path}/$filename');
    return file.writeAsString(content, flush: true);
  }

  /// Verileri belirtilen [format]'a dönüştürür, geçici dizine kaydeder
  /// ve sistemin paylaşım menüsünü açar.
  ///
  /// UI katmanı bu metodu `await` ile çağırır; tüm iş asenkron çalışır.
  ///
  /// Fırlatılabilecek hatalar:
  /// - [FileSystemException] — dosya yazma hatası
  /// - Platform paylaşım hatası (nadir)
  Future<void> exportAndShare(
    List<Asset> assets,
    List<Subscription> subs,
    ExportFormat format,
  ) async {
    final String content;
    final String filename;
    final today = _isoDate.format(DateTime.now());

    switch (format) {
      case ExportFormat.csv:
        content = generateCSV(assets, subs);
        filename = 'dueday_export_$today.csv';
      case ExportFormat.xml:
        content = generateXML(assets, subs);
        filename = 'dueday_export_$today.xml';
    }

    final file = await _saveToTempFile(content, filename);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'DueDay Veri Dışa Aktarımı — $today',
      ),
    );
  }
}
