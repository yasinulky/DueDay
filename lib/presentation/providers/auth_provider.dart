import 'package:due_day/features/assets/data/asset.dart';
import 'package:due_day/features/subscriptions/data/subscription.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:due_day/core/database/database_service.dart';
import 'package:due_day/core/services/service_providers.dart';
import 'package:due_day/data/repositories/auth_repository.dart';
import 'package:due_day/data/repositories/sync_repository.dart';
import 'package:due_day/data/repositories/user_repository.dart';

// ---------------------------------------------------------------------------
// Auth Durumu (State)
// ---------------------------------------------------------------------------

/// Kimlik doğrulama durumunu temsil eden immutable veri sınıfı.
///
/// UI katmanı bu sınıfın alanlarına göre hangi ekranı göstereceğini belirler:
/// - [isLoading] → Splash / yükleniyor göstergesi
/// - [isAuthenticated] → Ana uygulama (MainShell)
/// - `!isAuthenticated && !isLoading` → Login ekranı
class AuthState {
  /// Kimlik doğrulama kontrolü yapılıyor mu?
  final bool isLoading;

  /// Kullanıcı giriş yapmış mı? (geçerli token var mı?)
  final bool isAuthenticated;

  /// Hata mesajı (login/register başarısızlığı durumunda).
  final String? errorMessage;

  const AuthState({
    this.isLoading = false,
    this.isAuthenticated = false,
    this.errorMessage,
  });

  /// Mevcut durumun değiştirilmiş kopyasını oluşturur.
  AuthState copyWith({
    bool? isLoading,
    bool? isAuthenticated,
    String? errorMessage,
  }) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      errorMessage: errorMessage,
    );
  }
}

// ---------------------------------------------------------------------------
// Auth Notifier
// ---------------------------------------------------------------------------

/// Kullanıcının kimlik doğrulama durumunu yöneten StateNotifier.
///
/// **Sorumluluklar:**
/// - Uygulama başlangıcında token kontrolü (`checkAuthStatus`)
/// - Giriş işlemi (`login`) — Isar temizleme + pull
/// - Kayıt işlemi (`register`)
/// - Çıkış işlemi (`logout`) — Isar temizleme + state güncelleme
///
/// **Mimari Not:**
/// Bu notifier diğer provider'ları manuel olarak invalidate ETMEZ.
/// Diğer provider'lar (asset, subscription, profile) kendi `build()`
/// metodlarında `ref.watch(authStateProvider)` ile auth durumunu dinler
/// ve çıkış yapıldığında otomatik olarak kendilerini sıfırlar.
/// Bu sayede Riverpod kısır döngüleri (CircularDependencyError) önlenir.
///
/// **Veri Güvenliği:**
/// Her login/logout'ta Isar yerel veritabanı tamamen temizlenir.
/// Bu sayede farklı kullanıcılar arasında veri sızıntısı engellenir.
///
/// 401 Unauthorized durumunda [AuthInterceptor] tarafından
/// `forceLogout()` çağrılarak otomatik çıkış yapılır.
class AuthNotifier extends StateNotifier<AuthState> {
  final Ref _ref;

  AuthNotifier(this._ref) : super(const AuthState(isLoading: true)) {
    // Notifier oluşturulduğunda otomatik olarak token kontrolü yap
    checkAuthStatus();
  }

  // -------------------------------------------------------------------------
  // Token Kontrolü (Uygulama Başlangıcı)
  // -------------------------------------------------------------------------

  /// Güvenli depoda kayıtlı bir token olup olmadığını kontrol eder.
  ///
  /// Uygulama ilk açıldığında çağrılır. Token varsa kullanıcı
  /// doğrudan ana sayfaya yönlendirilir, yoksa login ekranı gösterilir.
  ///
  /// Token mevcut olduğunda, arka planda sessizce `pullData()` çalıştırır.
  /// Böylece başka cihazdan eklenen veriler otomatik olarak güncellenir.
  Future<void> checkAuthStatus() async {
    try {
      final storage = _ref.read(secureStorageServiceProvider);
      final token = await storage.getToken();

      if (token != null && token.isNotEmpty) {
        state = const AuthState(isAuthenticated: true);

        // Arka planda sessizce verileri güncelle (başka cihazdan eklenenler)
        _pullDataInBackground();
      } else {
        state = const AuthState(isAuthenticated: false);
      }
    } catch (e) {
      debugPrint('[Auth] Token kontrolü hatası: $e');
      state = const AuthState(isAuthenticated: false);
    }
  }

  // -------------------------------------------------------------------------
  // Giriş (Login)
  // -------------------------------------------------------------------------

  /// E-posta ve şifre ile giriş yapar.
  ///
  /// **Veri Güvenliği Akışı:**
  /// 1. Isar'daki tüm tabloları temizle (önceki kullanıcının kalıntıları)
  /// 2. Backend'e login isteği at, token'ı kaydet
  /// 3. Sunucudan yeni kullanıcının verilerini çek (`pullData()` — await)
  /// 4. Pull tamamlandıktan sonra state'i `isAuthenticated: true` yap
  ///
  /// Bu sıra sayesinde:
  /// - Yeni giren kullanıcı asla başkasının verisini göremez
  /// - Dashboard açıldığında veriler zaten yüklenmiş olur
  /// - Login butonundaki CircularProgressIndicator veriler gelene kadar döner
  Future<void> login(String email, String password) async {
    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      // ⚠️ KRİTİK: Önce yerel veritabanını temizle (hard reset)
      await _clearLocalData();

      final authRepo = _ref.read(authRepositoryProvider);
      await authRepo.login(email, password);

      // ⚠️ KRİTİK: Veriler Isar'a yazılmadan Dashboard'a geçme!
      // Pull tamamlanana kadar isLoading: true kalır, buton dönmeye devam eder.
      await _pullDataAndLog();

      // Veriler hazır — artık güvenle Dashboard'a geçebiliriz
      state = const AuthState(isAuthenticated: true);
    } catch (e) {
      state = AuthState(
        isAuthenticated: false,
        errorMessage: _friendlyError(e),
      );
    }
  }

  // -------------------------------------------------------------------------
  // Kayıt (Register)
  // -------------------------------------------------------------------------

  /// Yeni kullanıcı kaydı oluşturur.
  ///
  /// Kayıt başarılı olursa otomatik giriş yapılmaz — kullanıcı
  /// login ekranına yönlendirilir (başarı mesajı ile).
  ///
  /// Kayıt sırasında da Isar temizlenir, böylece kayıt sonrası
  /// login yapıldığında temiz bir başlangıç garanti edilir.
  ///
  /// Başarısızsa hata mesajı state'e yazılır.
  Future<bool> register(String fullName, String email, String password) async {
    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      // Isar'ı temizle — kayıt sonrası login'de temiz başlangıç
      await _clearLocalData();

      final authRepo = _ref.read(authRepositoryProvider);
      await authRepo.register(fullName, email, password);
      state = const AuthState(isAuthenticated: false);
      return true; // Kayıt başarılı — UI bunu yakalayıp login'e yönlendirir
    } catch (e) {
      state = AuthState(
        isAuthenticated: false,
        errorMessage: _friendlyError(e),
      );
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // Çıkış (Logout)
  // -------------------------------------------------------------------------

  /// Kullanıcıyı çıkış yapar.
  ///
  /// 1. Token güvenli depodan silinir
  /// 2. Isar yerel veritabanı tamamen temizlenir
  /// 3. State `unauthenticated` yapılır
  ///
  /// Diğer provider'lar (asset, subscription, profile) auth state'i
  /// dinledikleri için otomatik olarak kendilerini sıfırlar.
  /// AuthGate bu değişikliği dinleyerek login ekranını gösterir.
  Future<void> logout() async {
    try {
      final authRepo = _ref.read(authRepositoryProvider);
      await authRepo.logout();
    } catch (e) {
      debugPrint('[Auth] Logout işlemi sırasında hata: $e');
    } finally {
      // Hata olsa bile yerel verileri temizle ve kullanıcıyı dışarı at
      await _clearLocalData();
      state = const AuthState(isAuthenticated: false);
    }
  }

  // -------------------------------------------------------------------------
  // Hesap Silme (Delete Account)
  // -------------------------------------------------------------------------

  /// Kullanıcının hesabını kalıcı olarak siler.
  ///
  /// **Akış:**
  /// 1. Backend'e `DELETE /users/me` isteği at → hesap ve ilişkili veriler silinir
  /// 2. Cihazdan JWT token'ı sil
  /// 3. Isar yerel veritabanını tamamen temizle
  /// 4. State'i `unauthenticated` yap → AuthGate login ekranını gösterir
  ///
  /// Hata durumunda state'e hata mesajı yazılır, işlem durdurulur.
  Future<void> deleteAccount() async {
    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      // 1. Backend'den hesabı sil
      final userRepo = _ref.read(userRepositoryProvider);
      await userRepo.deleteAccount();

      // 2. JWT token'ı cihazdan sil
      final storage = _ref.read(secureStorageServiceProvider);
      await storage.deleteToken();

      // 3. Yerel veritabanını temizle
      await _clearLocalData();

      // 4. Login ekranına yönlendir
      state = const AuthState(isAuthenticated: false);

      debugPrint('[Auth] Hesap başarıyla silindi — tüm veriler temizlendi.');
    } catch (e) {
      state = AuthState(
        isAuthenticated: true, // Hata olduysa oturumu koru
        errorMessage: _friendlyError(e),
      );
    }
  }

  // -------------------------------------------------------------------------
  // Zorla Çıkış (401 Interceptor)
  // -------------------------------------------------------------------------

  /// API'den 401 Unauthorized yanıtı alındığında AuthInterceptor
  /// tarafından çağrılır.
  ///
  /// Token'ı siler, Isar'ı temizler ve kullanıcıyı login ekranına yönlendirir.
  Future<void> forceLogout() async {
    try {
      final storage = _ref.read(secureStorageServiceProvider);
      await storage.deleteToken();
    } catch (e) {
      debugPrint('[Auth] Force Logout işlemi sırasında hata: $e');
    } finally {
      await _clearLocalData();
      state = const AuthState(isAuthenticated: false);
    }
  }

  // -------------------------------------------------------------------------
  // Hata Mesajı Güvenlik Ağı
  // -------------------------------------------------------------------------

  /// Ham exception nesnesinden kullanıcı dostu hata mesajı çıkarır.
  ///
  /// Repository katmanı zaten kullanıcı dostu mesajlar üretir,
  /// ama beklenmeyen bir exception türü buraya kadar ulaşırsa
  /// teknik detayların UI'a sızmasını engeller.
  String _friendlyError(Object e) {
    final raw = e.toString().replaceFirst('Exception: ', '');

    // Teknik hata imzalarını yakala ve kullanıcı dostu mesajla değiştir
    if (raw.contains('status code') ||
        raw.contains('DioException') ||
        raw.contains('SocketException') ||
        raw.contains('HandshakeException') ||
        raw.contains('FormatException') ||
        raw.contains('XMLHttpRequest') ||
        raw.contains('ClientException')) {
      return 'Bir sorun oluştu. Lütfen tekrar deneyin.';
    }

    return raw;
  }

  // -------------------------------------------------------------------------
  // Yardımcı Fonksiyonlar (Dahili)
  // -------------------------------------------------------------------------

  /// Isar veritabanındaki tüm tabloları temizler.
  ///
  /// **Kullanım senaryoları:**
  /// - Login öncesi: Önceki kullanıcının kalıntılarını sil
  /// - Logout: Çıkış yapan kullanıcının verilerini cihazdan kaldır
  /// - 401 Force Logout: Token süresi dolduğunda güvenlik için temizle
  ///
  /// Bu işlem, farklı kullanıcılar arasında veri sızıntısını önler.
  Future<void> _clearLocalData() async {
    try {
      final isar = _ref.read(isarProvider);
      await isar.writeTxn(() async {
        await isar.assets.clear();
        await isar.subscriptions.clear();
      });
      debugPrint('[Auth] Isar yerel veritabanı temizlendi.');
    } catch (e) {
      // Isar henüz başlatılmamış olabilir — kritik değil, devam et
      debugPrint('[Auth] Isar temizleme hatası (görmezden geliniyor): $e');
    }
  }

  /// Sunucudan verileri çeker ve sonucu loglar (senkron — await edilebilir).
  ///
  /// Login akışında kullanılır. Pull tamamlanana kadar `isLoading: true`
  /// kalır, böylece kullanıcı Dashboard'a veriler hazır olduktan sonra geçer.
  ///
  /// Pull hatası login'i engellemez — hata loglanır ve akış devam eder.
  /// Kullanıcı Dashboard'a geçtikten sonra manuel "Senkronize Et" ile
  /// tekrar deneyebilir.
  Future<void> _pullDataAndLog() async {
    try {
      final syncRepo = _ref.read(syncRepositoryProvider);
      final result = await syncRepo.pullData();
      debugPrint('[Auth] Giriş sonrası veri çekildi: $result');
    } catch (e) {
      debugPrint(
        '[Auth] Giriş sonrası pull hatası (görmezden geliniyor): $e',
      );
    }
  }

  /// Uygulama açılışında (`checkAuthStatus`) arka planda sessizce
  /// `pullData()` çağırır.
  ///
  /// Başka cihazdan eklenen verilerin otomatik güncellenmesini sağlar.
  /// Ana sayfayı bloklamaz — hata olursa sessizce loglanır.
  void _pullDataInBackground() {
    Future.microtask(() async {
      try {
        final syncRepo = _ref.read(syncRepositoryProvider);
        final result = await syncRepo.pullData();
        debugPrint('[Auth] Arka plan veri çekme tamamlandı: $result');
      } catch (e) {
        debugPrint(
          '[Auth] Arka plan pull hatası (görmezden geliniyor): $e',
        );
      }
    });
  }
}

// ---------------------------------------------------------------------------
// Riverpod Provider
// ---------------------------------------------------------------------------

/// Kimlik doğrulama durumunu yöneten provider.
///
/// **Kullanım:**
/// - Durum izleme: `ref.watch(authStateProvider)` → `AuthState`
/// - Giriş: `ref.read(authStateProvider.notifier).login(email, password)`
/// - Çıkış: `ref.read(authStateProvider.notifier).logout()`
/// - Kayıt: `ref.read(authStateProvider.notifier).register(...)`
final authStateProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref);
});
