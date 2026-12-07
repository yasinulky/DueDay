import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:due_day/data/repositories/user_repository.dart';
import 'package:due_day/presentation/providers/auth_provider.dart';

// ---------------------------------------------------------------------------
// Profil State Yönetimi
// ---------------------------------------------------------------------------

/// Giriş yapmış kullanıcının profil bilgilerini yöneten AsyncNotifier.
///
/// **Sorumluluklar:**
/// - Uygulama açıldığında (veya hesap sekmesine geçildiğinde) profil verilerini yükler
/// - `AsyncValue<UserProfile>` olarak loading, data ve error durumlarını yönetir
/// - `refresh()` ile profil verilerini yeniden çeker
///
/// **Auth Awareness:**
/// `authStateProvider`'ı dinler. Kullanıcı çıkış yaptığında (unauthenticated)
/// state otomatik olarak boş bir profil'e döner — stale veri gösterilmez.
///
/// **Kullanım (UI):**
/// ```dart
/// final profileAsync = ref.watch(profileProvider);
/// profileAsync.when(
///   data: (profile) => Text(profile.fullName),
///   loading: () => ShimmerPlaceholder(),
///   error: (e, _) => Text('Hata: $e'),
/// );
/// ```
class ProfileNotifier extends AsyncNotifier<UserProfile> {
  /// Notifier oluşturulduğunda otomatik olarak profil verilerini yükler.
  ///
  /// Auth state'i dinler — çıkış yapıldığında otomatik yeniden build olur
  /// ve boş profil döndürür.
  @override
  Future<UserProfile> build() async {
    // Auth state'i dinle — çıkış yapıldığında otomatik yeniden build
    final authState = ref.watch(authStateProvider);
    if (!authState.isAuthenticated) {
      return UserProfile.empty(); // Çıkış yapılmış — boş profil döndür
    }

    return _fetchProfile();
  }

  /// Profil verilerini sunucudan çeker.
  Future<UserProfile> _fetchProfile() async {
    final userRepo = ref.read(userRepositoryProvider);
    final profile = await userRepo.fetchMe();
    debugPrint('[Profile] Profil yüklendi: ${profile.fullName}');
    return profile;
  }

  /// Profil verilerini yeniden yükler (pull-to-refresh vb. için).
  ///
  /// State'i loading'e çevirir, ardından güncel verileri çeker.
  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _fetchProfile());
  }
}

// ---------------------------------------------------------------------------
// Riverpod Provider
// ---------------------------------------------------------------------------

/// Kullanıcı profil bilgilerini yöneten provider.
///
/// **Kullanım:**
/// - Durum izleme: `ref.watch(profileProvider)` → `AsyncValue<UserProfile>`
/// - Yenileme: `ref.read(profileProvider.notifier).refresh()`
final profileProvider =
    AsyncNotifierProvider<ProfileNotifier, UserProfile>(() {
  return ProfileNotifier();
});
