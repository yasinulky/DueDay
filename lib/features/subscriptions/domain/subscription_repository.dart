import 'package:due_day/features/subscriptions/data/subscription.dart';

/// Abonelik verileri için soyut (abstract) repository arayüzü.
///
/// Bu arayüz, veri kaynağından bağımsız bir sözleşme (contract) tanımlar.
/// Lokal (Isar) ve uzak (Supabase) implementasyonlar bu arayüzü uygular.
abstract class SubscriptionRepository {
  /// Tüm abonelikleri getirir.
  Future<List<Subscription>> getAllSubscriptions();

  /// Aktif aboneliklerin toplam aylık maliyetini hesaplar.
  Future<double> getTotalMonthlyCost();

  /// ID ile tek bir abonelik getirir.
  Future<Subscription?> getSubscriptionById(int id);

  /// Yeni bir abonelik ekler ve ID'sini döndürür.
  Future<int> addSubscription(Subscription subscription);

  /// Mevcut bir aboneliği günceller.
  Future<void> updateSubscription(Subscription subscription);

  /// ID ile bir aboneliği siler.
  Future<void> deleteSubscription(int id);
}
