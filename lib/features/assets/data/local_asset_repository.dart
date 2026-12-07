import 'package:isar/isar.dart';

import 'package:due_day/features/assets/data/asset.dart';
import 'package:due_day/features/assets/domain/asset_repository.dart';

/// [AssetRepository] arayüzünün Isar (lokal) implementasyonu.
///
/// Tüm CRUD işlemlerini Isar veritabanı üzerinden gerçekleştirir.
/// Offline-first mimari için birincil veri kaynağıdır.
class LocalAssetRepository implements AssetRepository {
  final Isar _isar;

  LocalAssetRepository(this._isar);

  @override
  Future<List<Asset>> getAllAssets() async {
    return _isar.assets.where().findAll();
  }

  @override
  Future<List<Asset>> getAssetsWithExpiringWarranty({int withinDays = 30}) async {
    final now = DateTime.now();
    final threshold = now.add(Duration(days: withinDays));

    return _isar.assets
        .filter()
        .warrantyEndDateBetween(now, threshold)
        .findAll();
  }

  @override
  Future<Asset?> getAssetById(int id) async {
    return _isar.assets.get(id);
  }

  @override
  Future<int> addAsset(Asset asset) async {
    late int id;
    await _isar.writeTxn(() async {
      id = await _isar.assets.put(asset);
    });
    return id;
  }

  @override
  Future<void> updateAsset(Asset asset) async {
    await _isar.writeTxn(() async {
      await _isar.assets.put(asset);
    });
  }

  @override
  Future<void> deleteAsset(int id) async {
    await _isar.writeTxn(() async {
      await _isar.assets.delete(id);
    });
  }
}
