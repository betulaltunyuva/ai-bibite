import 'package:flutter/material.dart';

/// Öğünler ekranı için pastel renk teması
class MealsTheme {
  // Arka plan renkleri
  static const Color background = Color(0xFFFFFFFF);
  static const Color cardSurface = Color(0xFFFFFFFF);
  static const Color cardBorder = Color(0xFFEBEBEB);
  
  // Metin renkleri
  static const Color titleText = Color(0xFF222222);
  static const Color descriptionText = Color(0xFF717171);
  
  // Input renkleri
  static const Color inputBackground = Color(0xFFF7F7F7);
  
  // Primary renkler
  static const Color primary = Color(0xFFFF385C);
  static const Color primaryHover = Color(0xFFE31C5F);
  
  // Secondary renkler
  static const Color secondaryBorder = Color(0xFF222222);
  static const Color secondaryText = Color(0xFF222222);
  
  // Öğün aksan renkleri (pastel)
  static const Color accentMorning = Color(0xFFFFE8B6); // Pastel sarı
  static const Color accentLunch = Color(0xFFFFD6D6);   // Pastel pembe
  static const Color accentDinner = Color(0xFFE6E1FF);  // Pastel lavanta
  
  // Banner renkleri (pastel mint)
  static const Color bannerBackground = Color(0xFFF7F7F7);
  static const Color bannerBorder = Color(0xFFEBEBEB);
  static const Color bannerIcon = Color(0xFF717171);
  
  // Gölge
  static BoxShadow get softShadow => BoxShadow(
    color: Colors.black.withOpacity(0.04),
    blurRadius: 8,
    offset: const Offset(0, 2),
    spreadRadius: 0,
  );
  
  static BoxShadow get cardShadow => BoxShadow(
    color: Colors.black.withOpacity(0.06),
    blurRadius: 12,
    offset: const Offset(0, 4),
    spreadRadius: 0,
  );
}


