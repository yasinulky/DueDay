import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/database/database_service.dart';
import 'core/services/notification_service.dart';
import 'core/services/service_providers.dart';
import 'core/services/share_intent_service.dart';
import 'core/theme/app_theme.dart';
import 'presentation/providers/auth_provider.dart';
import 'presentation/screens/auth/login_screen.dart';
import 'presentation/screens/main_shell.dart';

/// Uygulamanın tüm navigasyonuna erişim sağlayan global anahtar.
///
/// [ShareIntentService] gibi servisler bu anahtar üzerinden
/// doğrudan sayfa yönlendirmesi yapabilir (context bağımsız).
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Türkçe tarih formatlama desteğini başlat
  await initializeDateFormatting('tr_TR', null);

  // Uygulama açılmadan önce Isar veritabanını başlat
  final isar = await initDatabase();

  // Yerel bildirim motorunu yapılandır
  final notificationService = NotificationService();
  await notificationService.initialize();

  // Kullanıcının bildirim tercihini kontrol et — sadece açıksa izin iste
  bool isNotifEnabled = true;
  try {
    final prefs = await SharedPreferences.getInstance();
    isNotifEnabled = prefs.getBool('notifications_enabled') ?? true;
  } catch (_) {
    // Platform kanalı hazır değilse (ör. Windows) varsayılan: açık
  }
  if (isNotifEnabled) {
    await notificationService.requestPermissions();
  }

  // Paylaşım dinleyicisini yapılandır
  final shareIntentService = ShareIntentService(navigatorKey: navigatorKey);

  runApp(
    ProviderScope(
      overrides: [
        // Isar instance'ını tüm provider ağacına enjekte et
        isarProvider.overrideWithValue(isar),
        // Başlatılmış bildirim servisini enjekte et
        notificationServiceProvider.overrideWithValue(notificationService),
        // Paylaşım servisini enjekte et
        shareIntentServiceProvider.overrideWithValue(shareIntentService),
      ],
      child: const DueDayApp(),
    ),
  );
}

class DueDayApp extends StatefulWidget {
  const DueDayApp({super.key});

  @override
  State<DueDayApp> createState() => _DueDayAppState();
}

class _DueDayAppState extends State<DueDayApp> {
  late ShareIntentService _shareIntentService;

  @override
  void initState() {
    super.initState();
    // Widget ağacı hazır olduktan sonra dinleyicileri başlat
    // (navigatorKey'in bağlanması için bir frame bekle)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _shareIntentService = ShareIntentService(navigatorKey: navigatorKey);
      _shareIntentService.initialize();
    });
  }

  @override
  void dispose() {
    _shareIntentService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DueDay — Varlık ve Abonelik Yöneticisi',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      home: const AuthGate(),
    );
  }
}

// ---------------------------------------------------------------------------
// Auth Gate — Kimlik Doğrulama Kapısı
// ---------------------------------------------------------------------------

/// Kullanıcının oturum durumuna göre doğru ekranı gösteren kapı widget.
///
/// [authStateProvider]'ı dinler:
/// - **`isLoading`** → Splash/yükleniyor ekranı (token kontrolü yapılıyor)
/// - **`isAuthenticated`** → [MainShell] (ana uygulama)
/// - **`!isAuthenticated`** → [LoginScreen] (giriş ekranı)
///
/// Bu widget sayesinde 401 Unauthorized durumunda [AuthInterceptor]
/// state'i sıfırladığında, kullanıcı otomatik olarak login ekranına döner.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);
    final colorScheme = Theme.of(context).colorScheme;

    // Token kontrolü yapılıyor — splash göster
    if (authState.isLoading) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Uygulama ikonu
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [colorScheme.primary, colorScheme.tertiary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: colorScheme.primary.withValues(alpha: 0.3),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Icon(
                  Icons.event_available_rounded,
                  size: 40,
                  color: colorScheme.onPrimary,
                ),
              ),
              const SizedBox(height: 24),
              CircularProgressIndicator(
                color: colorScheme.primary,
                strokeWidth: 3,
              ),
            ],
          ),
        ),
      );
    }

    // Giriş yapılmış — ana uygulamayı göster
    if (authState.isAuthenticated) {
      return const MainShell();
    }

    // Giriş yapılmamış — login ekranını göster
    return const LoginScreen();
  }
}
