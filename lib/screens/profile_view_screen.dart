import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/app_colors.dart';
import 'login_screen.dart';
import 'edit_profile_screen.dart';
import 'settings_screen.dart';
import 'support_screen.dart';
import 'statistics/statistics_screen.dart';
import '../services/supabase_helper.dart';
import '../services/nutrition_calculator_service.dart';
import '../services/user_mood_service.dart' show UserMoodService, MoodType;

class ProfileViewScreen extends StatefulWidget {
  const ProfileViewScreen({super.key});

  @override
  State<ProfileViewScreen> createState() => _ProfileViewScreenState();
}

class _ProfileViewScreenState extends State<ProfileViewScreen> {
  final supabase = Supabase.instance.client;
  final SupabaseHelper _supabaseHelper = SupabaseHelper();
  final UserMoodService _moodService = UserMoodService();

  Map<String, dynamic>? _profileData;
  bool _loading = true;
  MoodType _currentMood = MoodType.neutral;
  bool _moodLoading = true;

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadUserMood();
  }

  Future<void> _loadProfile() async {
    setState(() => _loading = true);

    try {
      final user = supabase.auth.currentUser;
      if (user == null) {
        setState(() {
          _loading = false;
        });
        return;
      }

      final result = await _supabaseHelper.executeQuerySilent(
        () => supabase
            .from('profiles')
            .select()
            .eq('id', user.id)
            .maybeSingle(),
      );

      if (mounted) {
        setState(() {
          _profileData = result != null ? Map<String, dynamic>.from(result) : null;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadUserMood() async {
    setState(() => _moodLoading = true);

    try {
      final user = supabase.auth.currentUser;
      if (user == null) {
        setState(() {
          _moodLoading = false;
        });
        return;
      }

      final mood = await _moodService.getUserMood(user.id);

      if (mounted) {
        setState(() {
          _currentMood = mood;
          _moodLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _moodLoading = false;
        });
      }
    }
  }

  Future<void> _signOut() async {
    try {
      await supabase.auth.signOut();

      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Çıkış yapılırken hata oluştu: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showDeleteAccountDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Hesabı Sil',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.bold,
              color: AppColors.getPrimaryText(context),
            ),
          ),
          content: Text(
            'Bu işlem geri alınamaz. Hesabınız kalıcı olarak silinecektir.',
            style: GoogleFonts.inter(
              color: AppColors.getPrimaryText(context),
            ),
          ),
          backgroundColor: AppColors.getCardBackground(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Text(
                'Vazgeç',
                style: GoogleFonts.inter(
                  color: AppColors.getSecondaryText(context),
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _deleteAccount();
              },
              child: Text(
                'Evet, Sil',
                style: GoogleFonts.inter(
                  color: Colors.red,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _deleteAccount() async {
    try {
      final userId = supabase.auth.currentUser?.id;
      if (userId == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Kullanıcı bilgisi bulunamadı.'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      // profiles tablosunda delete_requested ve delete_requested_at güncelle
      await _supabaseHelper.executeWithRetry(
        operation: () => supabase
            .from('profiles')
            .update({
              'delete_requested': true,
              'delete_requested_at': DateTime.now().toIso8601String(),
            })
            .eq('id', userId),
        silent: false,
      );

      print('Hesap silme talebi kaydedildi - userId: $userId');

      // Bilgilendirme mesajı göster
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Hesap silme talebiniz alınmıştır. Hesabınız en kısa sürede silinecektir.',
              style: GoogleFonts.inter(),
            ),
            backgroundColor: AppColors.primaryGreen,
            duration: const Duration(seconds: 4),
          ),
        );
        await _signOut();
      }
    } catch (e) {
      print('Hesap silme işlemi başarısız: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Bir hata oluştu: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  String _getValue(String key) {
    if (_profileData == null) return 'Bilgi Yok';
    final value = _profileData![key];
    if (value == null) return 'Bilgi Yok';
    return value.toString();
  }

  String _getListValue(String key) {
    if (_profileData == null) return 'Bilgi Yok';
    final value = _profileData![key];
    if (value == null) return 'Bilgi Yok';
    if (value is List) {
      if (value.isEmpty) return 'Bilgi Yok';
      return value.join(', ');
    }
    if (value is String) {
      if (value.isEmpty) return 'Bilgi Yok';
      if (value.contains(',')) {
        return value;
      }
      return value;
    }
    return value.toString();
  }

  int? _ageValue() {
    final birthYear = _profileData?['birth_year'];
    final by = birthYear is int ? birthYear : int.tryParse('$birthYear');
    return NutritionCalculatorService.calculateAge(by);
  }

  /// Vücut kitle indeksi (boy/kilo varsa)
  double? _bmi() {
    final h = _profileData?['height'];
    final w = _profileData?['weight'];
    final height = h is num ? h.toDouble() : double.tryParse('$h');
    final weight = w is num ? w.toDouble() : double.tryParse('$w');
    if (height == null || weight == null || height <= 0) return null;
    final m = height / 100;
    return weight / (m * m);
  }

  @override
  Widget build(BuildContext context) {
    final age = _ageValue();
    final bmi = _bmi();
    final goal = _getValue('goal');
    final activity = _getValue('activity_level');
    final text = AppColors.getPrimaryText(context);

    return Scaffold(
      backgroundColor: AppColors.getBackground(context),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHero(goal, activity),

                  // Özet istatistikleri (hero'nun üstüne biner)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Transform.translate(
                      offset: const Offset(0, -28),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        decoration: BoxDecoration(
                          color: AppColors.getCardBackground(context),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.getBorderDivider(context)),
                          boxShadow: [AppColors.cardShadow],
                        ),
                        child: Row(
                          children: [
                            _statItem(
                              'Boy',
                              _getValue('height') == 'Bilgi Yok' ? '-' : '${_getValue('height')} cm',
                            ),
                            _statDivider(),
                            _statItem(
                              'Kilo',
                              _getValue('weight') == 'Bilgi Yok' ? '-' : '${_getValue('weight')} kg',
                            ),
                            _statDivider(),
                            _statItem('Yaş', age != null ? '$age' : '-'),
                            _statDivider(),
                            _statItem('VKİ', bmi != null ? bmi.toStringAsFixed(1) : '-'),
                          ],
                        ),
                      ),
                    ),
                  ),

                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Kişisel Bilgiler (açılır/kapanır)
                        _buildSectionCard(
                          context: context,
                          title: 'Kişisel Bilgiler',
                          expanded: _personalInfoExpanded,
                          onToggle: () => setState(
                              () => _personalInfoExpanded = !_personalInfoExpanded),
                          children: [
                            _buildInfoTile(
                              context: context,
                              icon: Icons.phone,
                              title: 'Telefon',
                              value: _getValue('phone'),
                            ),
                            _buildDivider(context),
                            _buildInfoTile(
                              context: context,
                              icon: Icons.person,
                              title: 'Cinsiyet',
                              value: _getValue('gender'),
                            ),
                            _buildDivider(context),
                            _buildInfoTile(
                              context: context,
                              icon: Icons.fitness_center,
                              title: 'Aktivite Düzeyi',
                              value: _getValue('activity_level'),
                            ),
                            _buildDivider(context),
                            _buildInfoTile(
                              context: context,
                              icon: Icons.flag,
                              title: 'Hedef',
                              value: _getValue('goal'),
                            ),
                            _buildDivider(context),
                            _buildInfoTile(
                              context: context,
                              icon: Icons.cake,
                              title: 'Yaş',
                              value: age != null ? '$age' : 'Bilgi Yok',
                            ),
                            _buildDivider(context),
                            _buildInfoTile(
                              context: context,
                              icon: Icons.height,
                              title: 'Boy',
                              value: _getValue('height') == 'Bilgi Yok'
                                  ? 'Bilgi Yok'
                                  : '${_getValue('height')} cm',
                            ),
                            _buildDivider(context),
                            _buildInfoTile(
                              context: context,
                              icon: Icons.monitor_weight,
                              title: 'Kilo',
                              value: _getValue('weight') == 'Bilgi Yok'
                                  ? 'Bilgi Yok'
                                  : '${_getValue('weight')} kg',
                            ),
                            _buildDivider(context),
                            _buildInfoTile(
                              context: context,
                              icon: Icons.warning,
                              title: 'Alerjiler',
                              value: _getListValue('allergies'),
                            ),
                            _buildDivider(context),
                            _buildInfoTile(
                              context: context,
                              icon: Icons.medical_services,
                              title: 'Hastalıklar',
                              value: _getListValue('diseases'),
                            ),
                            _buildDivider(context),
                            _buildInfoTile(
                              context: context,
                              icon: Icons.restaurant_menu,
                              title: 'Diyet Tipi',
                              value: _getValue('diet_type'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Menü
                        Container(
                          decoration: BoxDecoration(
                            color: AppColors.getCardBackground(context),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: AppColors.getBorderDivider(context)),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              _menuTile(
                                icon: Icons.edit_outlined,
                                title: 'Profili Düzenle',
                                subtitle: 'Bilgilerini güncelle',
                                onTap: () async {
                                  final result = await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => const EditProfileScreen(),
                                    ),
                                  );
                                  // Güncelleme yapıldıysa verileri yenile
                                  if (result == true) {
                                    _loadProfile();
                                    _loadUserMood();
                                  }
                                },
                              ),
                              _buildDivider(context),
                              _menuTile(
                                icon: Icons.bar_chart_rounded,
                                title: 'İstatistikler',
                                subtitle: 'Haftalık kalori ve makro özeti',
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => const StatisticsScreen()),
                                ),
                              ),
                              _buildDivider(context),
                              _menuTile(
                                icon: Icons.settings_outlined,
                                title: 'Ayarlar',
                                subtitle: 'Bildirimler, tema, güvenlik',
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                                ),
                              ),
                              _buildDivider(context),
                              _menuTile(
                                icon: Icons.help_outline_rounded,
                                title: 'Yardım ve Destek',
                                subtitle: 'SSS ve iletişim',
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => const SupportScreen()),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Çıkış Yap
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: OutlinedButton.icon(
                            onPressed: _signOut,
                            icon: const Icon(Icons.logout_rounded, size: 20),
                            label: const Text('Çıkış Yap'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: text,
                              side: BorderSide(
                                color: AppColors.getBorderDivider(context),
                                width: 1.5,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              textStyle: GoogleFonts.inter(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: TextButton(
                            onPressed: _showDeleteAccountDialog,
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFFD94F5C),
                              textStyle: GoogleFonts.inter(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: const Text('Hesabı Sil'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildHero(String goal, String activity) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 8,
        20,
        52,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primaryGreen,
            Color.lerp(AppColors.primaryGreen, Colors.black, 0.25)!,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
              Expanded(
                child: Text(
                  'Profil',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
          const SizedBox(height: 8),
          _buildMoodAvatar(context),
          const SizedBox(height: 14),
          Text(
            _getValue('name'),
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _getValue('email'),
            style: GoogleFonts.inter(
              fontSize: 13,
              color: Colors.white.withOpacity(0.8),
            ),
          ),
          if (goal != 'Bilgi Yok' || activity != 'Bilgi Yok') ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (goal != 'Bilgi Yok') _heroChip(Icons.flag_rounded, goal),
                if (activity != 'Bilgi Yok') _heroChip(Icons.bolt_rounded, activity),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _heroChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statItem(String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.getPrimaryText(context),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 12,
              color: AppColors.getSecondaryText(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statDivider() => Container(
        width: 1,
        height: 30,
        color: AppColors.getBorderDivider(context),
      );

  Widget _menuTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: AppColors.secondaryGreen,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: AppColors.primaryGreen, size: 22),
      ),
      title: Text(
        title,
        style: GoogleFonts.inter(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AppColors.getPrimaryText(context),
        ),
      ),
      subtitle: Text(
        subtitle,
        style: GoogleFonts.inter(
          fontSize: 12.5,
          color: AppColors.getSecondaryText(context),
        ),
      ),
      trailing: Icon(Icons.chevron_right_rounded, color: AppColors.getSecondaryText(context)),
    );
  }

  bool _personalInfoExpanded = false; // Kişisel bilgiler varsayılan kapalı

  Widget _buildSectionCard({
    required BuildContext context,
    required String title,
    required List<Widget> children,
    bool? expanded, // null: sabit açık kart, değilse açılır/kapanır
    VoidCallback? onToggle,
  }) {
    final collapsible = expanded != null;
    final titleText = Text(
      title,
      style: GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: AppColors.getPrimaryText(context),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: AppColors.getCardBackground(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.getBorderDivider(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (collapsible)
            InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(child: titleText),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: AppColors.getSecondaryText(context),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.all(16),
              child: titleText,
            ),
          if (!collapsible)
            ...children
          else
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeInOut,
              alignment: Alignment.topCenter,
              child: expanded
                  ? Column(children: children)
                  : const SizedBox(width: double.infinity),
            ),
        ],
      ),
    );
  }

  Widget _buildInfoTile({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String value,
  }) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primaryGreen),
      title: Text(
        title,
        style: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.getPrimaryText(context),
        ),
      ),
      trailing: Text(
        value,
        style: GoogleFonts.inter(
          fontSize: 14,
          color: value == 'Bilgi Yok' ? AppColors.getSecondaryText(context) : AppColors.getPrimaryText(context),
        ),
      ),
    );
  }

  Widget _buildDivider(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 56,
      color: AppColors.getBorderDivider(context),
    );
  }

  /// Dinamik yüz ifadesi avatar widget'ı (animasyonlu)
  Widget _buildMoodAvatar(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      transitionBuilder: (Widget child, Animation<double> animation) {
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.8, end: 1.0).animate(
              CurvedAnimation(
                parent: animation,
                curve: Curves.easeInOut,
              ),
            ),
            child: child,
          ),
        );
      },
      child: Container(
        key: ValueKey(_currentMood),
        width: 84,
        height: 84,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(
            color: Color(UserMoodService.getMoodColor(_currentMood)).withOpacity(0.3),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: Color(UserMoodService.getMoodColor(_currentMood)).withOpacity(0.2),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Center(
          child: _moodLoading
              ? SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      AppColors.primaryGreen,
                    ),
                  ),
                )
              : Text(
                  UserMoodService.getMoodEmoji(_currentMood),
                  style: const TextStyle(fontSize: 46),
                ),
        ),
      ),
    );
  }
}

