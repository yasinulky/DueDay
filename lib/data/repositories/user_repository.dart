import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:due_day/core/network/api_client.dart';

// ---------------------------------------------------------------------------
// Kullanıcı Profil Modeli
// ---------------------------------------------------------------------------

/// Backend'den dönen kullanıcı profil bilgilerini tutan immutable model.
///
/// `GET /api/v1/users/me` yanıtındaki JSON alanlarına karşılık gelir.
/// Hassas bilgiler (şifre hash'i) bu modelde yer almaz.
class UserProfile {
  /// Kullanıcının benzersiz tanımlayıcısı (UUID).
  final String id;

  /// Kullanıcının tam adı.
  final String fullName;

  /// Kullanıcının e-posta adresi.
  final String email;

  /// Hesabın oluşturulma zamanı (UTC).
  final DateTime createdAt;

  const UserProfile({
    required this.id,
    required this.fullName,
    required this.email,
    required this.createdAt,
  });

  /// Backend JSON yanıtından [UserProfile] oluşturur.
  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      fullName: json['full_name'] as String,
      email: json['email'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  /// Çıkış yapılmış (unauthenticated) durumda kullanılacak boş profil.
  ///
  /// Provider'lar auth state'i dinlerken, kullanıcı çıkış yaptığında
  /// bu placeholder değer döndürülür.
  factory UserProfile.empty() {
    return UserProfile(
      id: '',
      fullName: '',
      email: '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

// ---------------------------------------------------------------------------
// Kullanıcı Repository
// ---------------------------------------------------------------------------

/// Backend'deki `/api/v1/users/` endpoint'leri ile haberleşerek
/// kullanıcı profil bilgilerini çeken repository.
///
/// **Endpoint'ler:**
/// - `GET /users/me` — JWT token ile doğrulanmış kullanıcının profil bilgileri
///
/// Token ekleme işlemi [AuthInterceptor] tarafından otomatik yapılır.
class UserRepository {
  final Dio _dio;

  UserRepository(this._dio);

  // =========================================================================
  // Profil Bilgilerini Getir
  // =========================================================================

  /// Giriş yapmış kullanıcının profil bilgilerini sunucudan çeker.
  ///
  /// `AuthInterceptor` otomatik olarak JWT token'ı header'a ekler.
  /// Token geçersizse interceptor 401 yakalayıp force logout yapar.
  ///
  /// Başarılı yanıtta [UserProfile] döndürür.
  /// Hata durumunda [Exception] fırlatır.
  Future<UserProfile> fetchMe() async {
    try {
      final response = await _dio.get('/users/me');
      return UserProfile.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      final message = _extractErrorMessage(e);
      debugPrint('[User] Profil çekme hatası: $message');
      throw Exception(message);
    }
  }

  // =========================================================================
  // Hesap Silme
  // =========================================================================

  /// Giriş yapmış kullanıcının kendi hesabını kalıcı olarak siler.
  ///
  /// Backend'deki `DELETE /users/me` endpoint'ine istek atar.
  /// Cascade ayarı sayesinde kullanıcıya ait tüm varlıklar ve
  /// abonelikler de sunucudan silinir.
  ///
  /// Başarılı olursa sessizce tamamlanır (204 No Content).
  /// Hata durumunda [Exception] fırlatır.
  Future<void> deleteAccount() async {
    try {
      await _dio.delete('/users/me');
      debugPrint('[User] Hesap başarıyla silindi.');
    } on DioException catch (e) {
      final message = _extractErrorMessage(e);
      debugPrint('[User] Hesap silme hatası: $message');
      throw Exception(message);
    }
  }

  // =========================================================================
  // Yardımcı Fonksiyonlar
  // =========================================================================

  /// Dio hata yanıtından kullanıcıya gösterilebilir mesaj çıkarır.
  String _extractErrorMessage(DioException e) {
    final statusCode = e.response?.statusCode;

    // 400 Bad Request
    if (statusCode == 400) {
      return 'İstek işlenemedi. Lütfen tekrar deneyin.';
    }

    // 401 — Auth interceptor yakalar ama fallback olarak burada da karşıla
    if (statusCode == 401) {
      return 'Oturumunuz sona ermiş olabilir. Lütfen tekrar giriş yapın.';
    }

    // 403 Forbidden
    if (statusCode == 403) {
      return 'Bu işlem için yetkiniz bulunmuyor.';
    }

    // 404 Not Found
    if (statusCode == 404) {
      return 'Aradığınız bilgi bulunamadı.';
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

    return 'Bir sorun oluştu. Lütfen tekrar deneyin.';
  }
}

// ---------------------------------------------------------------------------
// Riverpod Provider
// ---------------------------------------------------------------------------

/// [UserRepository]'yi uygulama genelinde erişilebilir kılan provider.
///
/// [dioProvider] bağımlılığını enjekte eder. Token yönetimi
/// [AuthInterceptor] tarafından otomatik yapılır.
///
/// Kullanım:
/// ```dart
/// final userRepo = ref.read(userRepositoryProvider);
/// final profile = await userRepo.fetchMe();
/// ```
final userRepositoryProvider = Provider<UserRepository>((ref) {
  final dio = ref.watch(dioProvider);
  return UserRepository(dio);
});
