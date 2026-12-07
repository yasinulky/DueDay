import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/services/parsed_invoice.dart';
import '../../features/assets/data/asset.dart';
import '../../features/assets/presentation/asset_providers.dart';
import '../widgets/custom_text_field.dart';

/// Doğrulama ve Not Ekleme Ekranı.
///
/// PDF faturası `InvoiceParserService` ile işlendikten sonra
/// veritabanına kaydetmeden önce açılan doğrulama ekranı.
///
/// Regex ile algılanan veriler önceden doldurulur, kullanıcı
/// düzenleyebilir ve onaylayarak kaydedebilir.
/// 
/// Manuel giriş için de kullanılabilir (pdfFilePath null ise).
class ValidationScreen extends ConsumerStatefulWidget {
  final ParsedInvoice? parsedInvoice;
  final String? pdfFileName;
  final String? pdfFilePath;

  const ValidationScreen({
    super.key,
    this.parsedInvoice,
    this.pdfFileName,
    this.pdfFilePath,
  });

  @override
  ConsumerState<ValidationScreen> createState() => _ValidationScreenState();
}

class _ValidationScreenState extends ConsumerState<ValidationScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _vendorController;
  late final TextEditingController _amountController;
  late final TextEditingController _itemNameController;
  late final TextEditingController _noteController;

  DateTime _invoiceDate = DateTime.now();
  String _currency = 'TRY';
  double _warrantyMonths = 24;
  bool _isSaving = false;

  bool get _isManual => widget.pdfFilePath == null;

  @override
  void initState() {
    super.initState();
    final inv = widget.parsedInvoice;

    _vendorController = TextEditingController(text: inv?.vendorName ?? '');
    _amountController = TextEditingController(
      text: inv?.totalAmount != null ? inv!.totalAmount!.toStringAsFixed(2) : '',
    );
    _itemNameController = TextEditingController();
    _noteController = TextEditingController();

    if (inv?.invoiceDate != null) {
      _invoiceDate = inv!.invoiceDate!;
    }
    if (inv?.currency != null) {
      _currency = inv!.currency!;
    }
  }

  @override
  void dispose() {
    _vendorController.dispose();
    _amountController.dispose();
    _itemNameController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dateStr = DateFormat('dd MMM yyyy', 'tr_TR').format(_invoiceDate);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isManual ? 'Manuel Ekleme' : 'Fatura Doğrulama'),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
          children: [
            // --------------- PDF BAŞLIK ---------------
            if (!_isManual)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.4,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colorScheme.errorContainer.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.picture_as_pdf_rounded,
                        color: colorScheme.error,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.pdfFileName ?? '',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.parsedInvoice?.hasAnyData == true
                                ? 'Veriler otomatik algılandı — doğrula'
                                : 'Veri algılanamadı — manuel gir',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.parsedInvoice?.hasAnyData == true)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.auto_fix_high_rounded,
                              size: 14,
                              color: Colors.green.shade700,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Regex',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.green.shade700,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

            if (!_isManual) const SizedBox(height: 28),

            // --------------- ÜRÜN ADI ---------------
            _sectionTitle('Ürün Bilgisi'),
            const SizedBox(height: 12),
            CustomTextField(
              controller: _itemNameController,
              label: 'Ürün / Cihaz Adı',
              hint: 'Örn: MacBook Pro 14"',
              prefixIcon: Icons.devices_rounded,
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Ürün adı zorunlu' : null,
            ),

            const SizedBox(height: 20),

            // --------------- FİRMA ADI ---------------
            _sectionTitle('Fatura Detayları'),
            const SizedBox(height: 12),
            CustomTextField(
              controller: _vendorController,
              label: 'Firma / Satıcı Adı',
              hint: 'Örn: Apple Store, MediaMarkt',
              prefixIcon: Icons.storefront_rounded,
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Firma adı zorunlu' : null,
            ),

            const SizedBox(height: 16),

            // --------------- TARİH ---------------
            CustomTextField(
              controller: TextEditingController(text: dateStr),
              label: 'Fatura Tarihi',
              prefixIcon: Icons.calendar_today_rounded,
              readOnly: true,
              onTap: _pickDate,
            ),

            const SizedBox(height: 16),

            // --------------- TUTAR + BİRİM ---------------
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: CustomTextField(
                    controller: _amountController,
                    label: 'Tutar',
                    prefixIcon: Icons.payments_rounded,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                    ],
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Tutar zorunlu';
                      final parsed = double.tryParse(
                        v.trim().replaceAll(',', '.'),
                      );
                      if (parsed == null || parsed <= 0) {
                        return 'Geçerli bir tutar girin';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _currency,
                    decoration: const InputDecoration(labelText: 'Birim'),
                    items: const [
                      DropdownMenuItem(value: 'TRY', child: Text('₺ TRY')),
                      DropdownMenuItem(value: 'USD', child: Text('\$ USD')),
                      DropdownMenuItem(value: 'EUR', child: Text('€ EUR')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _currency = v);
                    },
                  ),
                ),
              ],
            ),

            const SizedBox(height: 28),

            // --------------- GARANTİ SÜRESİ ---------------
            _sectionTitle('Garanti Süresi'),
            const SizedBox(height: 4),
            Text(
              '${_warrantyMonths.round()} ay',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colorScheme.primary,
              ),
            ),
            Slider(
              value: _warrantyMonths,
              min: 1,
              max: 60,
              divisions: 59,
              label: '${_warrantyMonths.round()} ay',
              onChanged: (v) => setState(() => _warrantyMonths = v),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('1 ay', style: theme.textTheme.bodySmall),
                Text('60 ay', style: theme.textTheme.bodySmall),
              ],
            ),

            const SizedBox(height: 24),

            // --------------- KULLANICI NOTU ---------------
            _sectionTitle('Not (Opsiyonel)'),
            const SizedBox(height: 12),
            CustomTextField(
              controller: _noteController,
              label: 'Kullanıcı Notu',
              hint: 'Örn: Kutusu dolabın üstünde',
              prefixIcon: Icons.note_alt_rounded,
              maxLines: 3,
            ),
          ],
        ),
      ),

      // --------------- KAYDET BUTONU ---------------
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SizedBox(
            height: 56,
            child: FilledButton.icon(
              onPressed: _isSaving ? null : _submit,
              icon: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_circle_rounded),
              label: Text(
                _isSaving ? 'Kaydediliyor...' : 'Onayla ve Kaydet',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w600,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _invoiceDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => _invoiceDate = picked);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    try {
      final warrantyEnd = DateTime(
        _invoiceDate.year,
        _invoiceDate.month + _warrantyMonths.round(),
        _invoiceDate.day,
      );

      final amountStr = _amountController.text.trim().replaceAll(',', '.');
      final amount = double.parse(amountStr);

      final asset = Asset()
        ..itemName = _itemNameController.text.trim()
        ..companyVendor = _vendorController.text.trim()
        ..purchaseDate = _invoiceDate
        ..price = amount
        ..currency = _currency
        ..warrantyMonths = _warrantyMonths.round()
        ..warrantyEndDate = warrantyEnd
        ..pdfFilePath = widget.pdfFilePath
        ..userCustomNote = _noteController.text.trim().isNotEmpty
            ? _noteController.text.trim()
            : null;

      await ref.read(assetListProvider.notifier).addAsset(asset);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.white),
              const SizedBox(width: 8),
              Text('${asset.itemName} başarıyla kaydedildi!'),
            ],
          ),
          backgroundColor: Colors.green.shade700,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );

      Navigator.pop(context);
    } catch (e) {
      setState(() => _isSaving = false);
      if (!mounted) return;
      final errorMsg = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(child: Text(errorMsg)),
            ],
          ),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }
}
