import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:due_day/features/subscriptions/data/subscription.dart';
import 'package:due_day/features/subscriptions/presentation/subscription_providers.dart';
import 'package:due_day/presentation/widgets/custom_card.dart';
import 'package:due_day/presentation/widgets/subscription_icon.dart';
import 'package:due_day/presentation/widgets/empty_state.dart';
import 'package:due_day/presentation/screens/add_subscription_sheet.dart';

/// Abonelik yönetimi ekranı.
///
/// Tüm abonelikleri listeler, aktif/pasif durumlarına göre
/// filtreleme imkânı sunar. Swipe ile silme destekler.
class SubscriptionsPage extends ConsumerStatefulWidget {
  const SubscriptionsPage({super.key});

  @override
  ConsumerState<SubscriptionsPage> createState() => _SubscriptionsPageState();
}

class _SubscriptionsPageState extends ConsumerState<SubscriptionsPage> {
  _SubscriptionFilter _filter = _SubscriptionFilter.all;

  @override
  Widget build(BuildContext context) {
    final subscriptionsAsync = ref.watch(subscriptionListProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Aboneliklerim'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _showAddSubscription(context),
          ),
        ],
      ),
      body: Column(
        children: [
          // --------------- FİLTRE CHİP'LERİ ---------------
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: _SubscriptionFilter.values.map((filter) {
                final isSelected = _filter == filter;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    selected: isSelected,
                    label: Text(filter.label),
                    onSelected: (_) => setState(() => _filter = filter),
                    showCheckmark: false,
                    selectedColor: theme.colorScheme.secondaryContainer,
                  ),
                );
              }).toList(),
            ),
          ),

          // --------------- LİSTE ---------------
          Expanded(
            child: subscriptionsAsync.when(
              data: (subscriptions) {
                final filtered = _applyFilter(subscriptions);

                if (filtered.isEmpty) {
                  return EmptyState(
                    icon: Icons.subscriptions_outlined,
                    message: subscriptions.isEmpty
                        ? 'Henüz abonelik eklenmedi'
                        : 'Bu filtrede abonelik bulunamadı.',
                    subtitle: subscriptions.isEmpty
                        ? 'Sağ üstteki + butonundan ilk aboneliğini\nekleyerek giderlerini takip et!'
                        : null,
                    actionLabel: subscriptions.isEmpty ? 'Abonelik Ekle' : null,
                    onAction: subscriptions.isEmpty
                        ? () => _showAddSubscription(context)
                        : null,
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    return _buildSubscriptionTile(
                        context, ref, filtered[index]);
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Hata: $e')),
            ),
          ),
        ],
      ),
    );
  }

  List<Subscription> _applyFilter(List<Subscription> subscriptions) {
    switch (_filter) {
      case _SubscriptionFilter.all:
        return subscriptions;
      case _SubscriptionFilter.active:
        return subscriptions.where((s) => s.isActive).toList();
      case _SubscriptionFilter.inactive:
        return subscriptions.where((s) => !s.isActive).toList();
    }
  }

  Widget _buildSubscriptionTile(
      BuildContext context, WidgetRef ref, Subscription sub) {
    final dateStr =
        DateFormat('dd MMM yyyy', 'tr_TR').format(sub.nextBillingDate);
    final daysUntil =
        sub.nextBillingDate.difference(DateTime.now()).inDays;
    final billingLabel =
        sub.billingCycle == BillingCycle.monthly ? 'Aylık' : 'Yıllık';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Dismissible(
        key: ValueKey(sub.id),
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
          subtitle: '$billingLabel · Sonraki: $dateStr'
              '${daysUntil <= 7 ? " ($daysUntil gün)" : ""}',
          trailing: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${sub.amount.toStringAsFixed(0)} ${sub.currency}',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: sub.isActive
                      ? Colors.green.withValues(alpha: 0.12)
                      : Colors.grey.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  sub.isActive ? 'Aktif' : 'Pasif',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: sub.isActive ? Colors.green : Colors.grey,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          onTap: () {
            ref
                .read(subscriptionListProvider.notifier)
                .toggleSubscriptionStatus(sub.id);
          },
        ),
      ),
    );
  }

  void _showAddSubscription(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AddSubscriptionSheet(),
    );
  }
}

enum _SubscriptionFilter {
  all('Tümü'),
  active('Aktif'),
  inactive('Pasif');

  final String label;
  const _SubscriptionFilter(this.label);
}
