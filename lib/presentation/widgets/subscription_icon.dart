import 'package:flutter/material.dart';

/// Popüler abonelik servislerinin ikon ve renk haritası.
///
/// Material Icons kullanarak harici asset gerektirmez.
/// Servis adına göre otomatik ikon ve renk döndürür.
class SubscriptionIcon extends StatelessWidget {
  final String serviceName;
  final double size;

  const SubscriptionIcon({
    super.key,
    required this.serviceName,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    final info = getServiceInfo(serviceName);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: info.color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(size * 0.25),
      ),
      child: Center(
        child: Icon(
          info.icon,
          color: info.color,
          size: size * 0.55,
        ),
      ),
    );
  }

  /// Servis adına göre ikon ve renk bilgisini döndürür.
  static ServiceInfo getServiceInfo(String name) {
    final key = name.toLowerCase().trim();

    return _serviceMap[key] ??
        ServiceInfo(
          icon: Icons.subscriptions_rounded,
          color: Colors.blueGrey,
          displayName: name,
        );
  }

  /// Şablon listesi — popüler servisler.
  static List<ServiceInfo> get popularServices => _serviceMap.values.toList();

  static final Map<String, ServiceInfo> _serviceMap = {
    'netflix': ServiceInfo(
      icon: Icons.movie_rounded,
      color: const Color(0xFFE50914),
      displayName: 'Netflix',
    ),
    'spotify': ServiceInfo(
      icon: Icons.music_note_rounded,
      color: const Color(0xFF1DB954),
      displayName: 'Spotify',
    ),
    'youtube premium': ServiceInfo(
      icon: Icons.play_circle_filled_rounded,
      color: const Color(0xFFFF0000),
      displayName: 'YouTube Premium',
    ),
    'apple music': ServiceInfo(
      icon: Icons.library_music_rounded,
      color: const Color(0xFFFA243C),
      displayName: 'Apple Music',
    ),
    'disney+': ServiceInfo(
      icon: Icons.castle_rounded,
      color: const Color(0xFF0063E5),
      displayName: 'Disney+',
    ),
    'amazon prime': ServiceInfo(
      icon: Icons.local_shipping_rounded,
      color: const Color(0xFF00A8E1),
      displayName: 'Amazon Prime',
    ),
    'twitch': ServiceInfo(
      icon: Icons.videogame_asset_rounded,
      color: const Color(0xFF9146FF),
      displayName: 'Twitch',
    ),
    'icloud': ServiceInfo(
      icon: Icons.cloud_rounded,
      color: const Color(0xFF3693F3),
      displayName: 'iCloud',
    ),
    'chatgpt plus': ServiceInfo(
      icon: Icons.smart_toy_rounded,
      color: const Color(0xFF10A37F),
      displayName: 'ChatGPT Plus',
    ),
    'xbox game pass': ServiceInfo(
      icon: Icons.sports_esports_rounded,
      color: const Color(0xFF107C10),
      displayName: 'Xbox Game Pass',
    ),
  };
}

/// Servis bilgilerini tutan veri sınıfı.
class ServiceInfo {
  final IconData icon;
  final Color color;
  final String displayName;

  const ServiceInfo({
    required this.icon,
    required this.color,
    required this.displayName,
  });
}
