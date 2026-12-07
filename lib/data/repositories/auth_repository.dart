import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:due_day/core/network/api_client.dart';
import 'package:due_day/core/services/secure_storage_service.dart';
import 'package:due_day/core/services/service_providers.dart';

// ---------------------------------------------------------------------------
// Kimlik Doğrulama Repository
// ---------------------------------------------------------------------------

/// Backend'deki `/api/v1/auth/` endpoint'leri ile haberleşerek
/// kullanıcı giriş, kayıt ve çıkış işlemlerini yöneten repository.
///
/// **Endpoint'ler:**
/// - `POST /auth/login` — OAuth2PasswordRequestForm (form-urlencoded)
/// - `POST /auth/register` — JSON body (full_name, email, password)
///
/// Token yönetimi [SecureStorageService] üzerinden yapılır.
class AuthRepository {
  final Dio _dio;
  final SecureStorageService _storage;

  AuthRepository(this._dio, this._storage);

  // =========================================================================
  // LOGIN — Kullanıcı Girişi
  // =========================================================================

  /// E-posta ve şifre ile giriş yapar.
  ///
  /// Backend `OAuth2PasswordRequestForm` beklediği için istek
  /// `application/x-www-form-urlencoded` formatında gönderilir.
  ///
  /// **Önemli:** OAuth2 standardında form alanı `username` olarak adlandırılır.
  /// Bu projede `username` = kullanıcının e-posta adresidir.
  ///
  /// Başarılı giriş sonrası dönen `access_token` güvenli depoya kaydedilir.
  ///
  /// [email]: Kullanıcının e-posta adresi (backend'de `username` alanı).
  /// [password]: Kullanıcının şifresi.
  ///
  /// Başarısızlık durumunda [Exception] fırlatır.
  Future<void> login(String email, String password) async {
    try {
      final response = await _dio.post(
        '/auth/login',
        data: 'username=${Uri.encodeQueryComponent(email)}&password=${Uri.encodeQueryComponent(password)}',
        options: Options(
          // OAuth2PasswordRequestForm form-urlencoded bekler
          contentType: Headers.formUrlEncodedContentType,
        ),
      );

      final accessToken = response.data['access_token'] as String?;

      if (accessToken == null || accessToken.isEmpty) {
        throw Exception('Sunucudan geçerli bir token alınamadı.');
      }

      // Token'ı güvenli depoya kaydet
      await _storage.saveToken(accessToken);

      debugPrint('[Auth] Giriş başarılı — token kaydedildi.');
    } on DioException catch (e) {
      final message = _extractErrorMessage(e);
      debugPrint('[Auth] Giriş hatası: $message');
      throw Exception(message);
    }
  }

  // =========================================================================
  // REGISTER — Yeni Kullanıcı Kaydı
  // =========================================================================

  /// Yeni kullanıcı hesabı oluşturur.
  ///
  /// Backend JSON body bekler: `{ full_name, email, password }`
  ///
  /// Kayıt başarılı olursa otomatik giriş YAPILMAZ.
  /// Kullanıcı login ekranına yönlendirilir.
  ///
  /// [fullName]: Kullanıcının tam adı.
  /// [email]: Kullanıcının e-posta adresi.
  /// [password]: Kullanıcının şifresi (min 6 karakter).
  ///
  /// Başarısızlık durumunda [Exception] fırlatır.
  Future<void> register(String fullName, String email, String password) async {
    try {
      await _dio.post(
        '/auth/register',
        data: {
          'full_name': fullName,
          'email': email,
          'password': password,
        },
      );

      debugPrint('[Auth] Kayıt başarılı — $email');
    } on DioException catch (e) {
      final message = _extractErrorMessage(e);
      debugPrint('[Auth] Kayıt hatası: $message');
      throw Exception(message);
    }
  }

  // =========================================================================
  // LOGOUT — Çıkış
  // =========================================================================

  /// Kullanıcıyı çıkış yapar.
  ///
  /// Güvenli depodaki token silinir. Backend'e ayrıca bir istek atılmaz
  /// (JWT stateless olduğundan sunucu tarafında invalidation gerekmez).
  Future<void> logout() async {
    await _storage.deleteToken();
    debugPrint('[Auth] Çıkış yapıldı — token silindi.');
  }

  // =========================================================================
  // Yardımcı Fonksiyonlar
  // =========================================================================

  /// Dio hata yanıtından kullanıcıya gösterilebilir mesaj çıkarır.
  String _extractErrorMessage(DioException e) {
    final statusCode = e.response?.statusCode;

    // 400 Bad Request — Geçersiz istek (eksik/hatalı alan)
    if (statusCode == 400) {
      return 'Girdiğiniz bilgilerde bir sorun var. Lütfen tüm alanları kontrol edip tekrar deneyin.';
    }

    // 401 Unauthorized — Yanlış e-posta veya şifre
    if (statusCode == 401) {
      return 'E-posta veya şifre hatalı. Lütfen bilgilerinizi kontrol edip tekrar deneyin.';
    }

    // 409 Conflict — Zaten kayıtlı e-posta (register)
    if (statusCode == 409) {
      return 'Bu e-posta adresi zaten kullanılıyor.';
    }

    // 422 Validation Error
    if (statusCode == 422) {
      return 'Girdiğiniz bilgilerde bir hata var. Lütfen kontrol edip tekrar deneyin.';
    }

    // Backend'den gelen yapılandırılmış hata mesajı (diğer durumlar)
    if (e.response?.data is Map) {
      final detail = (e.response!.data as Map)['detail'];
      if (detail != null) return detail.toString();
    }

    // Bağlantı hataları
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return 'Sunucuya bağlanılamadı. Lütfen internet bağlantınızı kontrol edin.';
    }

    if (e.type == DioExceptionType.connectionError) {
      return 'Sunucuya erişilemiyor. Lütfen daha sonra tekrar deneyin.';
    }

    // 5xx Sunucu hataları
    if (statusCode != null && statusCode >= 500) {
      return 'Sunucuda bir sorun oluştu. Lütfen daha sonra tekrar deneyin.';
    }

    return e.message ?? 'Bir sorun oluştu. Lütfen tekrar deneyin.';
  }
}

// ---------------------------------------------------------------------------
// Riverpod Provider
// ---------------------------------------------------------------------------

/// [AuthRepository]'yi uygulama genelinde erişilebilir kılan provider.
///
/// [dioProvider] ve [secureStorageServiceProvider] bağımlılıklarını enjekte eder.
///
/// Kullanım:
/// ```dart
/// final authRepo = ref.read(authRepositoryProvider);
/// await authRepo.login(email, password);
/// ```
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final dio = ref.watch(dioProvider);
  final storage = ref.watch(secureStorageServiceProvider);
  return AuthRepository(dio, storage);
});
