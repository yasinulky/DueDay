/// PDF'den regex veya AI ile ayıklanan fatura verisini taşıyan model.
///
/// Tüm alanlar nullable'dır çünkü her PDF'den her bilgi çıkarılamayabilir.
/// UI katmanındaki "Doğrulama Ekranı" bu modeli kullanıcıya gösterir ve
/// eksik/hatalı alanları düzeltmesine izin verir.
class ParsedInvoice {
  /// Faturayı kesen firma veya satıcının adı (Örn: "Apple", "MediaMarkt").
  final String? vendorName;

  /// Faturada tespit edilen tarih (Örn: 22.06.2026).
  final DateTime? invoiceDate;

  /// Faturadaki toplam tutar (Örn: 1500.00).
  final double? totalAmount;

  /// Tespit edilen para birimi (Örn: "TRY", "USD", "EUR").
  final String? currency;

  /// PDF'den çıkarılan ham metin — hata ayıklama ve ilerideki AI
  /// işlemleri için saklanır.
  final String rawText;

  /// Verinin regex mi yoksa AI ile mi çıkarıldığını belirtir.
  final ParseSource source;

  const ParsedInvoice({
    this.vendorName,
    this.invoiceDate,
    this.totalAmount,
    this.currency,
    required this.rawText,
    this.source = ParseSource.regex,
  });

  /// Hiçbir veri bulunamadığında kullanılacak boş instance.
  factory ParsedInvoice.empty(String rawText) => ParsedInvoice(rawText: rawText);

  /// En az bir anlamlı alan algılandı mı?
  bool get hasAnyData =>
      vendorName != null || invoiceDate != null || totalAmount != null;

  @override
  String toString() =>
      'ParsedInvoice(vendor: $vendorName, date: $invoiceDate, '
      'amount: $totalAmount $currency, source: $source)';
}

/// Verinin hangi kaynaktan ayıklandığını belirten enum.
enum ParseSource {
  /// Düzenli ifadeler (Regex) ile çıkarıldı.
  regex,

  /// Gemini / OpenAI API gibi bir AI servisiyle çıkarıldı.
  ai,
}
