import 'package:flutter/material.dart';

/// Uygulama genel renk teması - Airbnb tarzı: beyaz zemin, mercan (Rausch) vurgu.
/// Not: `primaryGreen` adı geriye dönük uyumluluk için korunuyor; değeri artık mercan.
class AppColors {
  // Ana renkler (Logo referansı)
  static const Color primaryGreen = Color(0xFFFF385C); // Ana vurgu (Rausch)
  static const Color secondaryGreen = Color(0xFFFFF0F2); // Soft vurgu zemini
  
  // Arka plan renkleri (Light Mode)
  static const Color background = Color(0xFFFFFFFF); // Ana arka plan
  static const Color cardBackground = Color(0xFFFFFFFF); // Kart arka planı
  static const Color borderDivider = Color(0xFFEBEBEB); // Border / divider
  
  // Arka plan renkleri (Dark Mode)
  static const Color backgroundDark = Color(0xFF121212); // Dark arka plan
  static const Color cardBackgroundDark = Color(0xFF1E1E1E); // Dark kart arka planı
  static const Color borderDividerDark = Color(0xFF2E2E2E); // Dark border / divider
  
  // Metin renkleri (Light Mode)
  static const Color primaryText = Color(0xFF222222); // Ana metin
  static const Color secondaryText = Color(0xFF717171); // İkincil metin
  
  // Metin renkleri (Dark Mode)
  static const Color primaryTextDark = Color(0xFFF5F5F5); // Dark ana metin
  static const Color secondaryTextDark = Color(0xFFB0B0B0); // Dark ikincil metin
  
  // Context-aware getters
  static Color getBackground(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark 
        ? backgroundDark 
        : background;
  }
  
  static Color getCardBackground(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark 
        ? cardBackgroundDark 
        : cardBackground;
  }
  
  static Color getBorderDivider(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark 
        ? borderDividerDark 
        : borderDivider;
  }
  
  static Color getPrimaryText(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark 
        ? primaryTextDark 
        : primaryText;
  }
  
  static Color getSecondaryText(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark 
        ? secondaryTextDark 
        : secondaryText;
  }
  
  // Progress bar renkleri
  static const Color progressFilled = Color(0xFFFFFFFF); // Dolu kısım
  static const Color progressEmpty = Color(0x80FFFFFF); // Boş kısım (yarı transparan beyaz)
  
  // Aksan renkleri (Yemek ekle butonları için)
  static const Color accentCamera = Color(0xFFFF385C); // Kamera - mercan
  static const Color accentGallery = Color(0xFF222222); // Galeri - koyu
  static const Color accentBarcode = Color(0xFF008489); // Barkod - Babu
  static const Color accentManual = Color(0xFFFC642D); // Manuel - Arches
  
  // Su takibi renkleri
  static const Color waterFilled = Color(0xFF8ED1F5); // Dolu damla - açık mavi
  static const Color waterEmpty = Color(0xFFE0E0E0); // Boş damla - açık gri
  
  // Gölgeler
  static BoxShadow get softShadow => BoxShadow(
    color: Colors.black.withOpacity(0.06),
    blurRadius: 10,
    offset: const Offset(0, 2),
    spreadRadius: 0,
  );
  
  static BoxShadow get cardShadow => BoxShadow(
    color: Colors.black.withOpacity(0.10),
    blurRadius: 16,
    offset: const Offset(0, 4),
    spreadRadius: 0,
  );
  
  // Bottom navigation
  static const Color navActive = Color(0xFFFF385C); // Aktif ikon
  static const Color navInactive = Color(0xFF9E9E9E); // Pasif ikon
}

