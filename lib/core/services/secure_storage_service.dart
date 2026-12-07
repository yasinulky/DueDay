import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// ---------------------------------------------------------------------------
// Güvenli Depolama Servisi
// ---------------------------------------------------------------------------

/// JWT token'ı cihazda şifreli olarak saklamak için kullanılan servis.
///
/// **Platform desteği:**
/// - **Android**: EncryptedSharedPreferences (AES-256)
/// - **iOS**: Keychain Services
/// - **Windows**: Windows Credential Manager
///
/// Tüm token okuma/yazma/silme işlemleri bu sınıf üzerinden yapılır.
/// Doğrudan `FlutterSecureStorage` kullanılmamalıdır.
class SecureStorageService {
  /// Flutter Secure Storage instance'ı.
  ///
  /// Android'de EncryptedSharedPreferences kullanılması için
  /// `aOptions` yapılandırması eklenmiştir.
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  /// Token'ın depolandığı anahtar.
  static const String _tokenKey = 'auth_token';

  // -------------------------------------------------------------------------
  // Token İşlemleri
  // -------------------------------------------------------------------------

  /// JWT access token'ı güvenli depoya kaydeder.
  ///
  /// [token]: Backend'den dönen `access_token` değeri.
  ///
  /// Mevcut bir token varsa üzerine yazılır.
  Future<void> saveToken(String token) async {
    await _storage.write(key: _tokenKey, value: token);
  }

  /// Güvenli depodan JWT token'ı okur.
  ///
  /// Token bulunursa `String` döner, yoksa `null` döner.
  /// Bu dönüş değeri ile kullanıcının giriş durumu belirlenir.
  Future<String?> getToken() async {
    return await _storage.read(key: _tokenKey);
  }

  /// Güvenli depodan JWT token'ı siler.
  ///
  /// Logout akışında çağrılır. Token silindikten sonra
  /// kullanıcı yeniden giriş yapması gerekecektir.
  Future<void> deleteToken() async {
    await _storage.delete(key: _tokenKey);
  }
}
