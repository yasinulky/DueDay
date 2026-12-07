import 'package:isar/isar.dart';

part 'asset.g.dart';

@collection
class Asset {
  Id id = Isar.autoIncrement;

  @Index(type: IndexType.value)
  late String itemName; // Örn: Macbook Pro

  late String companyVendor; // Örn: Apple Store, Amazon
  
  late DateTime purchaseDate;
  
  late double price;
  
  late String currency;

  late int warrantyMonths; // Varsayılan: 24
  
  late DateTime warrantyEndDate;

  String? pdfFilePath; // Cihazdaki yerel dosya yolu
  
  String? userCustomNote; // Örn: "Kutusu dolabın üstünde"
}
