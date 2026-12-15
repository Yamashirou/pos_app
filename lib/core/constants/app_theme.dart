import 'package:flutter/material.dart';

class AppTheme {
  static const double tabletBreakpoint = 600.0;

  static const Color primaryColor = Color(0xFF0F766E); // Teal gelap
  static const Color dangerColor =
      Color(0xFFDC2626); // Merah (Stok tipis/habis)
  static const Color warningColor = Color(0xFFD97706); // Oranye (Belum sync)
  static const Color successColor =
      Color(0xFF16A34A); // Hijau (Stok aman/lunas)
  static const Color surfaceBg = Color(0xFFF8FAFC);

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryColor,
        primary: primaryColor,
        error: dangerColor,
        surface: surfaceBg,
      ),
      scaffoldBackgroundColor: surfaceBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
    );
  }
}
