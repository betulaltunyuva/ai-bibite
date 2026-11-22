import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'screens/login_screen.dart';
import 'screens/signup_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/home_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/forgot_password_screen.dart';
import 'services/theme_service.dart';

// Firebase Messaging Background Handler
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  print("BACKGROUND MESSAGE: ${message.notification?.title}");
}

Future<void> main() async {
  // WidgetsFlutterBinding'i hemen başlat
  WidgetsFlutterBinding.ensureInitialized();

  // Kaydedilmiş tema tercihini yükle (hızlı, yerel)
  await ThemeService().load();

  // Uygulamayı HEMEN başlat (Android splash ekranı minimum süre görünsün)
  runApp(const MyApp());

  // Tüm initialization'ları arka planda yap (await yok, hemen devam eder)
  _initializeAppInBackground();
}

// Initialization işlemlerini arka planda yap
Future<void> _initializeAppInBackground() async {
  // Supabase'i başlat
  try {
    await Supabase.initialize(
      url: 'https://ucrrhykwxsanswkxytsa.supabase.co',
      anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVjcnJoeWt3eHNhbnN3a3h5dHNhIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjUwMTA1NjQsImV4cCI6MjA4MDU4NjU2NH0.AlLiMba43jlw42-DTMj6zInG6gqK1LkuxFST4udA9o0',
    );
  } catch (e) {
    // Sessiz mod
  }

  // Firebase Core'u başlat
  try {
    print("Firebase: Initializing Firebase Core...");
    await Firebase.initializeApp();
    print("Firebase: Firebase Core initialized successfully");
  } catch (e, stackTrace) {
    print("Firebase Core ERROR: $e");
    print("Stack trace: $stackTrace");
    if (kDebugMode) {
      developer.log('Firebase Core initialization error: $e', name: 'Firebase');
    }
  }

  // Firebase Messaging Background Handler'ı kaydet (Firebase.initializeApp() sonrası)
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  // Firebase Notification Channel'ı oluştur
  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'high_importance_channel',
    'High Importance Notifications',
    description: 'Used for important notifications.',
    importance: Importance.high,
  );

  FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(channel);

  // Foreground bildirim gösterimini aktif et
  await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
    alert: true,
    badge: true,
    sound: true,
  );

  // Firebase Messaging permission request
  try {
    print("Firebase Messaging: Requesting permission...");
    final permissionStatus = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      announcement: true
    );
    print("Firebase Messaging: Permission status: $permissionStatus");

    // Token al ve yazdır
    print("Firebase Messaging: Getting token...");
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null) {
      print("FCM TOKEN FROM MAIN: $token");
    } else {
      print("FCM TOKEN FROM MAIN: null - Token alınamadı!");
    }

    // Token refresh listener
    FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
      print("NEW FCM TOKEN: $newToken");
    });
  } catch (e, stackTrace) {
    print("Firebase Messaging ERROR: $e");
    print("Stack trace: $stackTrace");
    if (kDebugMode) {
      developer.log('Firebase Messaging initialization error: $e', name: 'FirebaseMessaging');
    }
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final ThemeService _themeService = ThemeService();

  void _onThemeChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _themeService.addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    _themeService.removeListener(_onThemeChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AI BiBite',
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      themeMode: _themeService.themeMode,
      home: const LoginScreen(),
      routes: {
        '/login': (context) => const LoginScreen(),
        '/signup': (context) => const SignupScreen(),
        '/forgot-password': (context) => const ForgotPasswordScreen(),
        '/profile-info': (context) => const ProfileScreen(),
        '/home': (context) => const HomeScreen(),
        '/chat': (context) => const ChatScreen(),
      },
    );
  }
}

/// Tema: logo yeşili vurgu, yuvarlak köşeler.
ThemeData _buildTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  const brand = Color(0xFF2F6F3E);
  final bg = isDark ? const Color(0xFF1A1F1C) : const Color(0xFFF6FBF8);
  final surface = isDark ? const Color(0xFF2A2F2C) : Colors.white;
  final text = isDark ? const Color(0xFFF5F5F5) : const Color(0xFF1F2D24);
  final border = isDark ? const Color(0xFF3A3F3C) : const Color(0xFFE2EFE7);

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: brand,
      brightness: brightness,
      primary: brand,
      surface: surface,
    ),
  );

  return base.copyWith(
    primaryColor: brand,
    scaffoldBackgroundColor: bg,
    cardColor: surface,
    dividerColor: border,
    textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: text,
      displayColor: text,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: GoogleFonts.inter(
        color: text,
        fontSize: 17,
        fontWeight: FontWeight.w700,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: brand,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: text,
        side: BorderSide(color: text),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
  );
}
