import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'parsed_invoice.dart';

/// PDF faturalarından veri ayıklama servisi.
///
/// İki aşamalı çalışır:
/// 1. **Metin Çıkarma (Extraction):** Syncfusion PDF kütüphanesi ile
///    dosyadaki tüm sayfaları tarar ve ham metin çıkarır.
/// 2. **Veri Algılama (Parsing):** Regex kullanarak tarih, tutar ve
///    firma adı gibi yapısal bilgileri tespit eder.
///
/// Gelecek fazda `parseInvoiceWithAI` ile Gemini/OpenAI entegrasyonu
/// yapılabilecek şekilde tasarlanmıştır.
class InvoiceParserService {
  // -------------------------------------------------------------------------
  // 1. PDF'den Ham Metin Çıkarma
  // -------------------------------------------------------------------------

  /// Verilen dosya yolundaki PDF'den tüm sayfaların metnini çıkarır.
  ///
  /// Hata durumunda boş string döner ve log üretir.
  /// [filePath] cihaz üzerindeki dosyanın mutlak yolu olmalıdır.
  Future<String> extractTextFromPdf(String filePath) async {
    try {
      final file = File(filePath);

      if (!await file.exists()) {
        debugPrint('[InvoiceParser] Dosya bulunamadı: $filePath');
        return '';
      }

      final bytes = await file.readAsBytes();
      final PdfDocument document = PdfDocument(inputBytes: bytes);

      final StringBuffer buffer = StringBuffer();

      // Tüm sayfaları tara
      for (int i = 0; i < document.pages.count; i++) {
        final String pageText = PdfTextExtractor(
          document,
        ).extractText(startPageIndex: i);
        buffer.writeln(pageText);
      }

      document.dispose();

      final result = buffer.toString().trim();
      debugPrint(
        '[InvoiceParser] ${document.pages.count} sayfa tarandı, '
        '${result.length} karakter çıkarıldı.',
      );
      return result;
    } catch (e, stack) {
      debugPrint('[InvoiceParser] PDF metin çıkarma hatası: $e');
      debugPrint('[InvoiceParser] Stack: $stack');
      return '';
    }
  }

  // -------------------------------------------------------------------------
  // 2. Regex ile Veri Algılama
  // -------------------------------------------------------------------------

  /// Ham metinden regex kullanarak fatura verilerini ayıklar.
  ///
  /// Desteklenen formatlar:
  /// - Tarih: `22.06.2026`, `22/06/2026`, `2026-06-22`, `22 Haziran 2026`
  /// - Tutar: `1.500,00 TL`, `₺1500`, `1500.00 USD`, `€99,99`
  /// - Firma: "Fatura" / "Invoice" sonrası gelen ilk anlamlı satır
  ParsedInvoice parseWithRegex(String rawText) {
    if (rawText.isEmpty) {
      return ParsedInvoice.empty('');
    }

    final date = _extractDate(rawText);
    final amountResult = _extractAmount(rawText);
    final vendor = _extractVendor(rawText);

    final result = ParsedInvoice(
      vendorName: vendor,
      invoiceDate: date,
      totalAmount: amountResult?.$1,
      currency: amountResult?.$2,
      rawText: rawText,
      source: ParseSource.regex,
    );

    debugPrint('[InvoiceParser] Regex sonucu: $result');
    return result;
  }

  /// Tek adımda PDF yolu alır, metin çıkarır ve regex ile parse eder.
  Future<ParsedInvoice> processInvoice(String filePath) async {
    final rawText = await extractTextFromPdf(filePath);

    if (rawText.isEmpty) {
      return ParsedInvoice.empty('');
    }

    return parseWithRegex(rawText);
  }

  // -------------------------------------------------------------------------
  // 3. AI ile Veri Algılama (Gelecek Faz — Stub)
  // -------------------------------------------------------------------------

  /// **[GELECEK FAZ]** Gemini veya OpenAI API kullanarak fatura metninden
  /// yapısal veri çıkarır.
  ///
  /// Şu anda mock veri döner. Gerçek implementasyon için:
  /// 1. API anahtarını güvenli bir şekilde saklayın (env / secure storage).
  /// 2. [rawText] metnini API'ye prompt olarak gönderin.
  /// 3. Dönen JSON'ı [ParsedInvoice] nesnesine dönüştürün.
  Future<ParsedInvoice> parseInvoiceWithAI(String rawText) async {
    // Gemini API entegrasyonu
    //
    // Örnek prompt:
    // "Aşağıdaki fatura metninden firma adını, fatura tarihini,
    //  toplam tutarı ve para birimini JSON olarak çıkar:
    //  $rawText"

    debugPrint(
      '[InvoiceParser] AI parse henüz implemente edilmedi. '
      'Regex sonucuna geri dönülüyor.',
    );

    // Şimdilik regex sonucunu döndür
    return parseWithRegex(rawText);
  }

  // =========================================================================
  // Dahili Regex Yardımcıları
  // =========================================================================

  /// Metinden tarih çıkarır. Birden fazla tarih bulunursa en mantıklı olanı
  /// (fatura tarihi etiketine yakın olan) tercih eder.
  DateTime? _extractDate(String text) {
    // Türkçe ay isimleri haritası
    const monthNames = {
      'ocak': 1,
      'şubat': 2,
      'mart': 3,
      'nisan': 4,
      'mayıs': 5,
      'haziran': 6,
      'temmuz': 7,
      'ağustos': 8,
      'eylül': 9,
      'ekim': 10,
      'kasım': 11,
      'aralık': 12,
    };

    // Öncelik 1: "Fatura Tarihi: 22.06.2026" gibi etiketli tarih
    final labeledPattern = RegExp(
      r'(?:fatura\s*tarihi|tarih|date|invoice\s*date)\s*[:\-]?\s*'
      r'(\d{1,2})[./-](\d{1,2})[./-](\d{2,4})',
      caseSensitive: false,
    );
    final labeledMatch = labeledPattern.firstMatch(text);
    if (labeledMatch != null) {
      return _buildDate(
        labeledMatch.group(1)!,
        labeledMatch.group(2)!,
        labeledMatch.group(3)!,
      );
    }

    // Öncelik 2: "22 Haziran 2026" formatı
    final turkishDatePattern = RegExp(
      r'(\d{1,2})\s+('
      '${monthNames.keys.join('|')}'
      r')\s+(\d{4})',
      caseSensitive: false,
    );
    final turkishMatch = turkishDatePattern.firstMatch(text);
    if (turkishMatch != null) {
      final day = int.tryParse(turkishMatch.group(1)!) ?? 1;
      final monthStr = turkishMatch.group(2)!.toLowerCase();
      final month = monthNames[monthStr] ?? 1;
      final year = int.tryParse(turkishMatch.group(3)!) ?? 2024;
      return DateTime(year, month, day);
    }

    // Öncelik 3: ISO format "2026-06-22"
    final isoPattern = RegExp(r'(\d{4})-(\d{2})-(\d{2})');
    final isoMatch = isoPattern.firstMatch(text);
    if (isoMatch != null) {
      return _buildDate(
        isoMatch.group(3)!,
        isoMatch.group(2)!,
        isoMatch.group(1)!,
      );
    }

    // Öncelik 4: Etiketsiz "22.06.2026" veya "22/06/2026"
    final plainPattern = RegExp(r'(\d{1,2})[./-](\d{1,2})[./-](\d{2,4})');
    final plainMatch = plainPattern.firstMatch(text);
    if (plainMatch != null) {
      return _buildDate(
        plainMatch.group(1)!,
        plainMatch.group(2)!,
        plainMatch.group(3)!,
      );
    }

    return null;
  }

  /// Gün, ay, yıl string'lerinden DateTime oluşturur.
  DateTime? _buildDate(String dayStr, String monthStr, String yearStr) {
    try {
      final day = int.parse(dayStr);
      final month = int.parse(monthStr);
      var year = int.parse(yearStr);

      // 2 haneli yıl desteği: 26 -> 2026
      if (year < 100) year += 2000;

      if (month < 1 || month > 12 || day < 1 || day > 31) return null;

      return DateTime(year, month, day);
    } catch (_) {
      return null;
    }
  }

  /// Metinden tutar ve para birimi çıkarır.
  /// Dönen değer: (tutar, paraBirimi) veya null.
  (double, String)? _extractAmount(String text) {
    // Para birimi sembolleri ve kodları
    const currencyMap = {
      '₺': 'TRY',
      'tl': 'TRY',
      'try': 'TRY',
      r'$': 'USD',
      'usd': 'USD',
      '€': 'EUR',
      'eur': 'EUR',
      '£': 'GBP',
      'gbp': 'GBP',
    };

    // Öncelik 1: "Toplam: 1.500,00 TL" gibi etiketli tutar
    final labeledPattern = RegExp(
      r'(?:toplam|total|tutar|amount|genel\s*toplam|net\s*tutar|ödenecek)'
      r'\s*[:\-]?\s*'
      r'([₺$€£]?\s*[\d.,]+)\s*'
      r'(TL|TRY|USD|EUR|GBP|₺|\$|€|£)?',
      caseSensitive: false,
    );
    final labeledMatch = labeledPattern.firstMatch(text);
    if (labeledMatch != null) {
      final raw = labeledMatch.group(1)!;
      final currSuffix = labeledMatch.group(2);
      final amount = _parseAmountString(raw);
      if (amount != null) {
        final currency = _resolveCurrency(raw, currSuffix, currencyMap);
        return (amount, currency);
      }
    }

    // Öncelik 2: Sembol ile başlayan "₺1.500,00"
    final symbolPattern = RegExp(r'([₺$€£])\s*([\d.,]+)');
    final symbolMatch = symbolPattern.firstMatch(text);
    if (symbolMatch != null) {
      final symbol = symbolMatch.group(1)!;
      final amount = _parseAmountString(symbolMatch.group(2)!);
      if (amount != null) {
        final currency = currencyMap[symbol] ?? 'TRY';
        return (amount, currency);
      }
    }

    return null;
  }

  /// "1.500,00" veya "1500.00" gibi formatları double'a çevirir.
  double? _parseAmountString(String raw) {
    // Sembol ve boşlukları temizle
    var cleaned = raw.replaceAll(RegExp(r'[₺$€£\s]'), '');

    if (cleaned.isEmpty) return null;

    // Türk formatı: "1.500,00" → binlik ayracı nokta, ondalık virgül
    if (cleaned.contains(',') && cleaned.contains('.')) {
      if (cleaned.lastIndexOf('.') < cleaned.lastIndexOf(',')) {
        // Türk formatı
        cleaned = cleaned.replaceAll('.', '').replaceAll(',', '.');
      } else {
        // ABD formatı: "1,500.00"
        cleaned = cleaned.replaceAll(',', '');
      }
    } else if (cleaned.contains(',')) {
      // Sadece virgül var: "1500,00" → ondalık
      cleaned = cleaned.replaceAll(',', '.');
    }

    return double.tryParse(cleaned);
  }

  /// Para birimini çözümler.
  String _resolveCurrency(
    String rawAmount,
    String? suffix,
    Map<String, String> currencyMap,
  ) {
    // Suffix varsa öncelik ver
    if (suffix != null && suffix.isNotEmpty) {
      return currencyMap[suffix.toLowerCase()] ?? suffix.toUpperCase();
    }

    // Raw içindeki sembole bak
    for (final entry in currencyMap.entries) {
      if (rawAmount.contains(entry.key)) {
        return entry.value;
      }
    }

    return 'TRY'; // Varsayılan
  }

  /// Metinden firma/satıcı adı çıkarmaya çalışır.
  String? _extractVendor(String text) {
    // Öncelik 1: "Firma: X", "Satıcı: X", "Şirket: X"
    final labeledPattern = RegExp(
      r'(?:firma|şirket|satıcı|vendor|company|seller|mağaza)\s*[:\-]\s*(.+)',
      caseSensitive: false,
    );
    final labeledMatch = labeledPattern.firstMatch(text);
    if (labeledMatch != null) {
      final vendor = labeledMatch.group(1)!.trim();
      // İlk satırı al (çok satırlı olabilir)
      final firstLine = vendor.split('\n').first.trim();
      if (firstLine.isNotEmpty && firstLine.length < 100) {
        return firstLine;
      }
    }

    // Öncelik 2: Metnin ilk birkaç satırından anlamlı bir firma adı çıkar
    // (Genellikle faturanın en üstünde firma adı bulunur)
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    if (lines.isNotEmpty) {
      // İlk 5 satıra bak, tarih/sayı içermeyen ilk satırı firma adı say
      for (final line in lines.take(5)) {
        final isDate = RegExp(
          r'^\d{1,2}[./-]\d{1,2}[./-]\d{2,4}$',
        ).hasMatch(line);
        final isNumber = RegExp(r'^[\d.,₺$€£\s]+$').hasMatch(line);
        final isTooShort = line.length < 3;
        final isTooLong = line.length > 80;

        if (!isDate && !isNumber && !isTooShort && !isTooLong) {
          return line;
        }
      }
    }

    return null;
  }
}
