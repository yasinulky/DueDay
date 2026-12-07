import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar/isar.dart';
import 'package:path_provider/path_provider.dart';

import '../../features/subscriptions/data/subscription.dart';
import '../../features/assets/data/asset.dart';

/// Isar veritabanı örneğini uygulama genelinde erişilebilir kılan provider.
/// [initDatabase] çağrıldıktan sonra bu provider override edilerek kullanılır.
final isarProvider = Provider<Isar>((ref) {
  throw UnimplementedError(
    'isarProvider henüz başlatılmadı. '
    'main() içinde initDatabase() çağrıldıktan sonra override edilmelidir.',
  );
});

/// Uygulama başlatılmadan önce Isar veritabanını açan asenkron fonksiyon.
///
/// [getApplicationDocumentsDirectory] ile hem iOS hem Android'de güvenli
/// uygulama klasörünü bulur ve Isar instance'ını tüm koleksiyonlarla açar.
Future<Isar> initDatabase() async {
  final dir = await getApplicationDocumentsDirectory();

  final isar = await Isar.open(
    [SubscriptionSchema, AssetSchema],
    directory: dir.path,
    name: 'due_day_db',
  );

  return isar;
}
