import 'dart:async';

import 'package:flutter/material.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import 'invoice_parser_service.dart';
import 'parsed_invoice.dart';
import '../../presentation/screens/validation_screen.dart';

/// Dışarıdan paylaşılan PDF dosyalarını dinleyen ve işleyen servis.
///
/// İki senaryoyu yönetir:
/// 1. **Uygulama açıkken / arka plandayken** → `getMediaStream()` ile dinler
/// 2. **Uygulama kapalıyken** → `getInitialMedia()` ile yakalar
///
/// Gelen PDF dosyaları otomatik olarak [InvoiceParserService] ile parse edilir
/// ve kullanıcı doğrudan [ValidationScreen]'e yönlendirilir.
class ShareIntentService {
  final InvoiceParserService _parserService;
  final GlobalKey<NavigatorState> navigatorKey;

  StreamSubscription<List<SharedMediaFile>>? _mediaStreamSub;
  bool _isProcessing = false;

  ShareIntentService({
    required this.navigatorKey,
    InvoiceParserService? parserService,
  }) : _parserService = parserService ?? InvoiceParserService();

  // -------------------------------------------------------------------------
  // Başlatma & Dinleyici Kurulumu
  // -------------------------------------------------------------------------

  /// Paylaşım dinleyicilerini başlatır.
  ///
  /// Bu metot [main] içinde veya uygulama başlatıldıktan hemen sonra
  /// çağrılmalıdır.
  void initialize() {
    debugPrint('[ShareIntentService] Dinleyiciler başlatılıyor...');

    // 1. Uygulama arka plandayken veya açıkken gelen paylaşımları dinle
    _mediaStreamSub = ReceiveSharingIntent.instance
        .getMediaStream()
        .listen(
      _handleSharedFiles,
      onError: (error) {
        debugPrint('[ShareIntentService] Stream hatası: $error');
      },
    );

    // 2. Uygulama kapalıyken gelen paylaşımı al (cold start)
    ReceiveSharingIntent.instance.getInitialMedia().then((files) {
      _handleSharedFiles(files);
      // İşlendikten sonra intent'i sıfırla — tekrar işlenmesini engelle
      ReceiveSharingIntent.instance.reset();
    }).catchError((error) {
      debugPrint('[ShareIntentService] InitialMedia hatası: $error');
    });
  }

  /// Dinleyiciyi temizler. Uygulama kapandığında çağrılmalıdır.
  void dispose() {
    _mediaStreamSub?.cancel();
    _mediaStreamSub = null;
    debugPrint('[ShareIntentService] Dinleyiciler temizlendi.');
  }

  // -------------------------------------------------------------------------
  // Dosya İşleme
  // -------------------------------------------------------------------------

  /// Paylaşılan dosya listesini işler.
  ///
  /// Sadece ilk PDF dosyasını alır (çoklu paylaşımda bile). Eş zamanlı
  /// işleme çakışmasını önlemek için `_isProcessing` kilidi kullanır.
  Future<void> _handleSharedFiles(List<SharedMediaFile> files) async {
    if (files.isEmpty) return;
    if (_isProcessing) {
      debugPrint('[ShareIntentService] Zaten bir dosya işleniyor, atlanıyor.');
      return;
    }

    // İlk PDF dosyasını bul
    final pdfFile = files.firstWhere(
      (f) => f.path.toLowerCase().endsWith('.pdf'),
      orElse: () => files.first,
    );

    final filePath = pdfFile.path;
    if (!filePath.toLowerCase().endsWith('.pdf')) {
      debugPrint('[ShareIntentService] PDF olmayan dosya paylaşıldı: $filePath');
      _showErrorDialog(
        'Desteklenmeyen dosya türü',
        'DueDay yalnızca PDF faturalarını kabul eder. '
            'Lütfen bir PDF dosyası paylaşın.',
        showManualEntry: false,
      );
      return;
    }

    debugPrint('[ShareIntentService] PDF alındı: $filePath');
    _isProcessing = true;

    try {
      await _processAndNavigate(filePath, pdfFile.path.split('/').last);
    } finally {
      _isProcessing = false;
    }
  }

  /// PDF dosyasını parse eder ve ValidationScreen'e yönlendirir.
  Future<void> _processAndNavigate(String filePath, String fileName) async {
    final context = navigatorKey.currentContext;
    if (context == null) {
      debugPrint('[ShareIntentService] Navigator context bulunamadı.');
      return;
    }

    // Yükleniyor overlay göster
    _showLoadingOverlay(context);

    try {
      final parsed = await _parserService.processInvoice(filePath);

      // Overlay kapat
      if (navigatorKey.currentState?.canPop() == true) {
        navigatorKey.currentState?.pop();
      }

      // Dosya bozuksa veya hiç veri çıkarılamadıysa hata göster
      if (parsed.rawText.isEmpty && !parsed.hasAnyData) {
        _showErrorDialog(
          'Fatura Okunamadı',
          'Bu PDF dosyasından metin çıkarılamadı. '
              'Dosya bozuk olabilir veya taranmış (görsel) bir fatura olabilir.\n\n'
              'Bilgileri manuel olarak girmek ister misiniz?',
          showManualEntry: true,
          filePath: filePath,
          fileName: fileName,
        );
        return;
      }

      // Doğrulama ekranına yönlendir
      navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) => ValidationScreen(
            parsedInvoice: parsed,
            pdfFileName: fileName,
            pdfFilePath: filePath,
          ),
        ),
      );

      debugPrint('[ShareIntentService] ValidationScreen açıldı.');
    } catch (e, stack) {
      debugPrint('[ShareIntentService] İşleme hatası: $e');
      debugPrint('[ShareIntentService] Stack: $stack');

      // Overlay kapat (eğer hâlâ açıksa)
      if (navigatorKey.currentState?.canPop() == true) {
        navigatorKey.currentState?.pop();
      }

      _showErrorDialog(
        'İşleme Hatası',
        'PDF dosyası işlenirken beklenmeyen bir hata oluştu.\n\n'
            'Bilgileri manuel olarak girmek ister misiniz?',
        showManualEntry: true,
        filePath: filePath,
        fileName: fileName,
      );
    }
  }

  // -------------------------------------------------------------------------
  // UI Yardımcıları
  // -------------------------------------------------------------------------

  /// Dosya işlenirken şık bir yükleniyor overlay'i gösterir.
  void _showLoadingOverlay(BuildContext context) {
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
  }

  /// Hata durumunda şık bir dialog gösterir.
  ///
  /// [showManualEntry] `true` ise "Manuel Gir" butonu eklenir ve
  /// boş bir [ParsedInvoice] ile [ValidationScreen] açılır.
  void _showErrorDialog(
    String title,
    String message, {
    required bool showManualEntry,
    String? filePath,
    String? fileName,
  }) {
    final context = navigatorKey.currentContext;
    if (context == null) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(ctx).colorScheme.errorContainer.withValues(alpha: 0.6),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.warning_amber_rounded,
            color: Theme.of(ctx).colorScheme.error,
            size: 32,
          ),
        ),
        title: Text(title),
        content: Text(
          message,
          style: Theme.of(ctx).textTheme.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          if (showManualEntry && filePath != null && fileName != null)
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                navigatorKey.currentState?.push(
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
}
