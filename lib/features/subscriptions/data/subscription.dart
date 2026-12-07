import 'package:isar/isar.dart';

part 'subscription.g.dart';

@collection
class Subscription {
  Id id = Isar.autoIncrement;

  @Index(type: IndexType.value)
  late String name; // Örn: Netflix, Spotify

  late double amount;
  
  late String currency; // Örn: TRY, USD

  @Enumerated(EnumType.name)
  late BillingCycle billingCycle; // Aylık, Yıllık

  late DateTime nextBillingDate;

  bool isActive = true; // Durum
}

enum BillingCycle {
  monthly,
  yearly
}
