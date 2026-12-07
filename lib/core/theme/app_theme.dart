import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// DueDay uygulamasının Material 3 tema sistemi.
///
/// Açık ve koyu tema için tutarlı, premium bir tasarım dili sunar.
/// Google Fonts (Inter) ile modern tipografi sağlar.
class AppTheme {
  AppTheme._();

  // ---------------------------------------------------------------------------
  // Renk Sabitleri
  // ---------------------------------------------------------------------------

  static const Color _seedColor = Color(0xFF6750A4);

  /// Garanti durumu renkleri
  static const Color warrantyGood = Color(0xFF2E7D32);    // > 90 gün
  static const Color warningOrange = Color(0xFFE65100);    // ≤ 90 gün
  static const Color warningRed = Color(0xFFC62828);       // ≤ 30 gün
  static const Color expiredGrey = Color(0xFF757575);      // Süresi dolmuş

  // ---------------------------------------------------------------------------
  // Açık Tema
  // ---------------------------------------------------------------------------

  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: Brightness.light,
    );

    return _buildTheme(colorScheme);
  }

  // ---------------------------------------------------------------------------
  // Koyu Tema
  // ---------------------------------------------------------------------------

  static ThemeData get darkTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: Brightness.dark,
    );

    return _buildTheme(colorScheme);
  }

  // ---------------------------------------------------------------------------
  // Ortak Tema Oluşturucu
  // ---------------------------------------------------------------------------

  static ThemeData _buildTheme(ColorScheme colorScheme) {
    // Inter fontu Latin Extended (Türkçe: ç, ğ, ı, ö, ş, ü) desteğine sahiptir.
    // Yedek font olarak Roboto eklenir — Inter yüklenemezse veya
    // belirli glyph'ler eksikse Türkçe karakterler yine düzgün görünür.
    final baseTextTheme = GoogleFonts.interTextTheme(
      ThemeData(colorScheme: colorScheme).textTheme,
    );

    // Tüm text style'lara fontFamilyFallback ekle
    final textTheme = baseTextTheme.apply(
      fontFamilyFallback: ['Roboto', 'sans-serif'],
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      textTheme: textTheme,
      fontFamilyFallback: const ['Roboto', 'sans-serif'],

      // AppBar
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ),
      ),

      // Card
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        color: colorScheme.surface,
      ),

      // Input
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: colorScheme.primary,
            width: 1.5,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        labelStyle: textTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),

      // Bottom Navigation
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        height: 72,
        indicatorColor: colorScheme.secondaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface,
            );
          }
          return textTheme.labelMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          );
        }),
      ),

      // FAB
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primaryContainer,
        foregroundColor: colorScheme.onPrimaryContainer,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),

      // Chip
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),

      // Bottom Sheet
      bottomSheetTheme: BottomSheetThemeData(
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        backgroundColor: colorScheme.surface,
        showDragHandle: true,
      ),

      // Divider
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant.withValues(alpha: 0.3),
        thickness: 1,
      ),

      // Slider
      sliderTheme: SliderThemeData(
        activeTrackColor: colorScheme.primary,
        inactiveTrackColor: colorScheme.surfaceContainerHighest,
        thumbColor: colorScheme.primary,
        overlayColor: colorScheme.primary.withValues(alpha: 0.12),
        valueIndicatorColor: colorScheme.primaryContainer,
        valueIndicatorTextStyle: textTheme.labelMedium?.copyWith(
          color: colorScheme.onPrimaryContainer,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Garanti Durumu Yardımcıları
  // ---------------------------------------------------------------------------

  /// Kalan garanti gün sayısına göre uygun rengi döndürür.
  static Color warrantyColor(int remainingDays) {
    if (remainingDays <= 0) return expiredGrey;
    if (remainingDays <= 30) return warningRed;
    if (remainingDays <= 90) return warningOrange;
    return warrantyGood;
  }

  /// Kalan garanti gün sayısına göre uygun etiketi döndürür.
  static String warrantyLabel(int remainingDays) {
    if (remainingDays <= 0) return 'Süresi Doldu';
    if (remainingDays <= 30) return '$remainingDays gün kaldı!';
    if (remainingDays <= 90) return '$remainingDays gün kaldı';
    final months = (remainingDays / 30).round();
    return '~$months ay kaldı';
  }
}
