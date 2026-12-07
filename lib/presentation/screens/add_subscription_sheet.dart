import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/subscriptions/data/subscription.dart';
import '../../features/subscriptions/presentation/subscription_providers.dart';
import '../widgets/custom_text_field.dart';
import '../widgets/subscription_icon.dart';

/// Yeni abonelik ekleme alt sayfası (BottomSheet).
///
/// Popüler servisler için hazır şablonlar sunar.
/// Kullanıcı logoya tıklar, tutarı girer ve ekler.
class AddSubscriptionSheet extends ConsumerStatefulWidget {
  const AddSubscriptionSheet({super.key});

  @override
  ConsumerState<AddSubscriptionSheet> createState() =>
      _AddSubscriptionSheetState();
}

class _AddSubscriptionSheetState extends ConsumerState<AddSubscriptionSheet> {
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();
  BillingCycle _cycle = BillingCycle.monthly;
  String _currency = 'TRY';
  String? _selectedService;

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // --------------- BAŞLIK ---------------
              Text(
                'Abonelik Ekle',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Popüler bir servisi seç veya manuel ekle',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),

              // --------------- POPÜLER SERVİSLER IZGARASI ---------------
              Text(
                'Popüler Servisler',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.85,
                children: SubscriptionIcon.popularServices
                    .map((service) => _buildServiceTile(service))
                    .toList(),
              ),

              const SizedBox(height: 24),
              Divider(color: colorScheme.outlineVariant.withValues(alpha: 0.3)),
              const SizedBox(height: 16),

              // --------------- FORM ALANLARI ---------------
              CustomTextField(
                controller: _nameController,
                label: 'Abonelik Adı',
                prefixIcon: Icons.label_outlined,
                hint: 'Örn: Netflix, Spotify',
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  // Tutar
                  Expanded(
                    flex: 2,
                    child: CustomTextField(
                      controller: _amountController,
                      label: 'Tutar',
                      prefixIcon: Icons.payments_outlined,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Para birimi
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
              const SizedBox(height: 16),

              // Faturalama Döngüsü
              Text(
                'Ödeme Periyodu',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              SegmentedButton<BillingCycle>(
                segments: const [
                  ButtonSegment(
                    value: BillingCycle.monthly,
                    label: Text('Aylık'),
                    icon: Icon(Icons.calendar_month),
                  ),
                  ButtonSegment(
                    value: BillingCycle.yearly,
                    label: Text('Yıllık'),
                    icon: Icon(Icons.calendar_today),
                  ),
                ],
                selected: {_cycle},
                onSelectionChanged: (v) => setState(() => _cycle = v.first),
              ),

              const SizedBox(height: 32),

              // --------------- EKLE BUTONU ---------------
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: _submit,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text(
                    'Abonelik Ekle',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  Widget _buildServiceTile(ServiceInfo service) {
    final isSelected = _selectedService == service.displayName;
    final colorScheme = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedService = service.displayName;
          _nameController.text = service.displayName;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? colorScheme.primary
                : colorScheme.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
          color: isSelected
              ? colorScheme.primaryContainer.withValues(alpha: 0.3)
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SubscriptionIcon(serviceName: service.displayName, size: 36),
            const SizedBox(height: 6),
            Text(
              service.displayName,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  void _submit() {
    final name = _nameController.text.trim();
    final amountStr = _amountController.text.trim().replaceAll(',', '.');
    final amount = double.tryParse(amountStr);

    if (name.isEmpty || amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen ad ve geçerli bir tutar girin.')),
      );
      return;
    }

    final sub = Subscription()
      ..name = name
      ..amount = amount
      ..currency = _currency
      ..billingCycle = _cycle
      ..nextBillingDate = DateTime.now().add(
        _cycle == BillingCycle.monthly
            ? const Duration(days: 30)
            : const Duration(days: 365),
      )
      ..isActive = true;

    ref.read(subscriptionListProvider.notifier).addSubscription(sub);

    Navigator.pop(context);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$name eklendi!')));
  }
}
