import 'package:due_day/features/assets/data/asset.dart';

/// Duran varlık / garanti verileri için soyut (abstract) repository arayüzü.
///
/// Bu arayüz, veri kaynağından bağımsız bir sözleşme (contract) tanımlar.
/// Lokal (Isar) ve uzak (Supabase) implementasyonlar bu arayüzü uygular.
abstract class AssetRepository {
  /// Tüm varlıkları getirir.
  Future<List<Asset>> getAllAssets();

  /// Garantisi belirtilen gün sayısı içinde bitecek varlıkları getirir.
  Future<List<Asset>> getAssetsWithExpiringWarranty({int withinDays = 30});

  /// ID ile tek bir varlık getirir.
  Future<Asset?> getAssetById(int id);

  /// Yeni bir varlık ekler ve ID'sini döndürür.
  Future<int> addAsset(Asset asset);

  /// Mevcut bir varlığı günceller.
  Future<void> updateAsset(Asset asset);

  /// ID ile bir varlığı siler.
  Future<void> deleteAsset(int id);
}
