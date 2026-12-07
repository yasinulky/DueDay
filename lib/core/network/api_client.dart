import 'dart:convert';
import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:due_day/core/services/secure_storage_service.dart';
import 'package:due_day/core/services/service_providers.dart';
import 'package:due_day/presentation/providers/auth_provider.dart';

// ---------------------------------------------------------------------------
// Base URL Belirleme
// ---------------------------------------------------------------------------

/// Çalıştığı platforma göre doğru API adresini döndürür.
///
/// - **Android Emülatör**: `10.0.2.2` — host makinenin localhost'una yönlendirir.
/// - **Windows masaüstü / diğer**: `127.0.0.1` — doğrudan localhost.
///
/// Port ve versiyon prefixi sabit: `:8000/api/v1`
String _resolveBaseUrl() {
  // kIsWeb kontrolü: Web platformunda dart:io kullanılamaz
  if (kIsWeb) {
    return 'http://127.0.0.1:8000/api/v1';
  }

  if (Platform.isAndroid) {
    return 'http://10.0.2.2:8000/api/v1';
  }

  // Windows, macOS, Linux, iOS fiziksel cihaz
  return 'http://127.0.0.1:8000/api/v1';
}

// ---------------------------------------------------------------------------
// Auth Interceptor
// ---------------------------------------------------------------------------

/// Her HTTP isteğine JWT token ekleyen ve 401 yanıtlarını yakalayan interceptor.
///
/// **onRequest**: Güvenli depodan token okunur. Varsa `Authorization: Bearer <TOKEN>`
/// header'ı eklenir. Login/register gibi public endpoint'ler hariç tüm isteklere
/// otomatik olarak uygulanır.
///
/// **onError**: API'den `401 Unauthorized` dönerse:
/// 1. Token geçersiz veya süresi dolmuş demektir.
/// 2. `AuthNotifier.forceLogout()` çağrılarak state sıfırlanır.
/// 3. AuthGate bu değişikliği algılayıp Login ekranını gösterir.
class AuthInterceptor extends Interceptor {
  final SecureStorageService _storage;
  final Ref _ref;

  AuthInterceptor(this._storage, this._ref);

  /// İstek gönderilmeden önce token'ı header'a ekler.
  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    // Login ve register endpoint'lerine token ekleme
    final path = options.path;
    if (path.contains('/auth/login') || path.contains('/auth/register')) {
      return handler.next(options);
    }

    final token = await _storage.getToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }

    handler.next(options);
  }

  /// API'den 401 Unauthorized dönerse otomatik çıkış yapar.
  @override
  void onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (err.response?.statusCode == 401) {
      // Login isteğindeki 401'i auth interceptor'dan geçir
      // (yanlış şifre gibi durumlar — login UI'ı kendi hatasını gösterecek)
      final path = err.requestOptions.path;
      if (path.contains('/auth/login')) {
        return handler.next(err);
      }

      debugPrint('[Auth] 401 Unauthorized — Oturum sonlandırılıyor…');

      // State'i sıfırla → AuthGate login ekranına yönlendirecek
      try {
        _ref.read(authStateProvider.notifier).forceLogout();
      } catch (e) {
        debugPrint('[Auth] Force logout hatası: $e');
      }
    }

    handler.next(err);
  }
}

// ---------------------------------------------------------------------------
// Dio Fabrika Fonksiyonu
// ---------------------------------------------------------------------------

/// Uygulamanın tüm HTTP iletişimi için yapılandırılmış [Dio] instance'ı oluşturur.
///
/// **Yapılandırma:**
/// - Platform-bazlı Base URL
/// - `Content-Type` ve `Accept` header'ları `application/json`
/// - 15 saniyelik bağlantı ve yanıt zaman aşımı
/// - [AuthInterceptor]: Her isteğe JWT token ekler, 401'de logout yapar
/// - Debug modda istek/yanıt loglama interceptor'ı
Dio createDio(Ref ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: _resolveBaseUrl(),
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      responseType: ResponseType.bytes,
      headers: {
        'Content-Type': 'application/json; charset=utf-8',
        'Accept': 'application/json; charset=utf-8',
      },
    ),
  );

  // UTF-8 Decode Interceptor — Yanıtları kesinlikle UTF-8 olarak çözer
  // ResponseType.bytes ile alınan ham byte verisini utf8.decode ile
  // Türkçe karakter kaybı olmadan JSON'a dönüştürür.
  dio.interceptors.add(
    InterceptorsWrapper(
      onResponse: (response, handler) {
        if (response.data is List<int>) {
          final utf8Body = utf8.decode(response.data as List<int>, allowMalformed: true);
          try {
            response.data = jsonDecode(utf8Body);
          } catch (_) {
            // JSON değilse düz metin olarak bırak
            response.data = utf8Body;
          }
        }
        handler.next(response);
      },
    ),
  );

  // Auth Interceptor — Token ekleme ve 401 yakalama
  final storage = ref.read(secureStorageServiceProvider);
  dio.interceptors.add(AuthInterceptor(storage, ref));

  // Debug modda istek ve yanıtları logla
  if (kDebugMode) {
    dio.interceptors.add(
      LogInterceptor(
        requestHeader: true,
        requestBody: true,
        responseHeader: false,
        responseBody: true,
        error: true,
        logPrint: (obj) => debugPrint('[DueDay API] $obj'),
      ),
    );
  }

  return dio;
}

// ---------------------------------------------------------------------------
// Riverpod Provider
// ---------------------------------------------------------------------------

/// Uygulama genelinde tek bir [Dio] instance'ı sağlayan provider.
///
/// Tüm HTTP istekleri bu provider üzerinden yapılır.
/// Tek bir noktadan yönetim sayesinde header, interceptor ve base URL
/// değişiklikleri tüm uygulamaya otomatik yansır.
///
/// [AuthInterceptor] otomatik olarak dahil edilir:
/// - Her isteğe `Authorization: Bearer <TOKEN>` header'ı eklenir.
/// - 401 yanıtı alınırsa kullanıcı otomatik çıkış yapılır.
final dioProvider = Provider<Dio>((ref) {
  return createDio(ref);
});
