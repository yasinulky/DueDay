import 'package:isar/isar.dart';

import 'package:due_day/features/subscriptions/data/subscription.dart';
import 'package:due_day/features/subscriptions/domain/subscription_repository.dart';

/// [SubscriptionRepository] arayüzünün Isar (lokal) implementasyonu.
///
/// Tüm CRUD işlemlerini Isar veritabanı üzerinden gerçekleştirir.
/// Offline-first mimari için birincil veri kaynağıdır.
class LocalSubscriptionRepository implements SubscriptionRepository {
  final Isar _isar;

  LocalSubscriptionRepository(this._isar);

  @override
  Future<List<Subscription>> getAllSubscriptions() async {
    return _isar.subscriptions.where().findAll();
  }

  @override
  Future<double> getTotalMonthlyCost() async {
    final subscriptions = await _isar.subscriptions
        .filter()
        .isActiveEqualTo(true)
        .findAll();

    double total = 0;
    for (final sub in subscriptions) {
      if (sub.billingCycle == BillingCycle.yearly) {
        total += sub.amount / 12;
      } else {
        total += sub.amount;
      }
    }
    return total;
  }

  @override
  Future<Subscription?> getSubscriptionById(int id) async {
    return _isar.subscriptions.get(id);
  }

  @override
  Future<int> addSubscription(Subscription subscription) async {
    late int id;
    await _isar.writeTxn(() async {
      id = await _isar.subscriptions.put(subscription);
    });
    return id;
  }

  @override
  Future<void> updateSubscription(Subscription subscription) async {
    await _isar.writeTxn(() async {
      await _isar.subscriptions.put(subscription);
    });
  }

  @override
  Future<void> deleteSubscription(int id) async {
    await _isar.writeTxn(() async {
      await _isar.subscriptions.delete(id);
    });
  }
}
