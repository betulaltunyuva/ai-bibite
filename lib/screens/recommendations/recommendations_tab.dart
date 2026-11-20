import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/supabase_helper.dart';
import '../../services/chat_service.dart';
import '../../services/ai_daily_cache.dart';
import '../../services/nutrition_calculator_service.dart';

class RecommendationsTab extends StatefulWidget {
  const RecommendationsTab({super.key});

  @override
  State<RecommendationsTab> createState() => _RecommendationsTabState();
}

class _RecommendationsTabState extends State<RecommendationsTab> {
  final Color _mintColor = const Color(0xFF2E7D32);
  final supabase = Supabase.instance.client;
  final SupabaseHelper _supabaseHelper = SupabaseHelper();
  final ChatService _chatService = ChatService();
  final AiDailyCache _aiCache = AiDailyCache();

  Map<String, dynamic>? _profileData;
  List<Map<String, dynamic>> _recommendations = [];
  bool _loading = true;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _loadProfileAndGenerateRecommendations();
  }

  // [force]: true ise önbellek atlanır (kullanıcının bilinçli yenilemesi)
  Future<void> _loadProfileAndGenerateRecommendations({bool force = false}) async {
    setState(() {
      _loading = true;
      _error = false;
    });

    try {
      final user = supabase.auth.currentUser;
      if (user == null) {
        setState(() {
          _loading = false;
          _error = true;
        });
        return;
      }

      // Profil verilerini yükle
      final result = await _supabaseHelper.executeQuerySilent(
        () => supabase
            .from('profiles')
            .select()
            .eq('id', user.id)
            .maybeSingle(),
      );

      if (result == null) {
        setState(() {
          _loading = false;
          _error = true;
        });
        return;
      }

      setState(() {
        _profileData = Map<String, dynamic>.from(result);
      });

      // Gemini ile öneriler üret
      await _generateRecommendations(force: force);
    } catch (e) {
      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  Future<void> _generateRecommendations({bool force = false}) async {
    if (_profileData == null) return;

    final age = NutritionCalculatorService.calculateAge(
      _profileData!['birth_year'] as int?,
    );
    final weight = _profileData!['weight'] as int?;
    final gender = _profileData!['gender']?.toString() ?? '';
    final activityLevel = _profileData!['activity_level']?.toString() ?? '';
    final goal = _profileData!['goal']?.toString() ?? '';
    final allergies = _profileData!['allergies']?.toString() ?? '';
    final dietType = _profileData!['diet_type']?.toString() ?? '';

    // Öneri kategorileri
    final categories = [
      {
        'icon': Icons.local_dining,
        'key': 'breakfast',
        'title': 'Kahvaltı Önerisi',
        'color': Colors.orange,
        'prompt': _buildBreakfastPrompt(age, weight, gender, dietType, allergies, goal),
      },
      {
        'icon': Icons.water_drop,
        'key': 'water',
        'title': 'Su Tüketimi',
        'color': Colors.blue,
        'prompt': _buildWaterPrompt(weight, activityLevel),
      },
      {
        'icon': Icons.fitness_center,
        'key': 'exercise',
        'title': 'Egzersiz Önerisi',
        'color': Colors.purple,
        'prompt': _buildExercisePrompt(age, activityLevel, weight, goal),
      },
      {
        'icon': Icons.nightlight,
        'key': 'sleep',
        'title': 'Uyku Düzeni',
        'color': Colors.indigo,
        'prompt': _buildSleepPrompt(age, activityLevel),
      },
      {
        'icon': Icons.eco,
        'key': 'vegetable',
        'title': 'Sebze Tüketimi',
        'color': Colors.green,
        'prompt': _buildVegetablePrompt(allergies, dietType, goal),
      },
    ];

    const fallbackText = 'Öneri yüklenirken bir hata oluştu. Lütfen tekrar deneyin.';

    List<Map<String, dynamic>> buildCards(Map<String, String>? texts) {
      return categories.map((category) {
        var description = texts?[category['key'] as String];
        if (description == null || description.trim().isEmpty) {
          description = fallbackText;
        } else {
          description = description.trim();
          if (description.length > 200) {
            description = description.substring(0, 200) + '...';
          }
        }
        return {
          'icon': category['icon'],
          'title': category['title'],
          'description': description,
          'color': category['color'],
        };
      }).toList();
    }

    // Bugün için önbellekte öneriler varsa Gemini'yi çağırma
    if (!force) {
      final cached = await _aiCache.get('recommendations');
      final cachedTexts = cached == null ? null : _parseRecommendations(cached, categories);
      if (cachedTexts != null) {
        if (mounted) {
          setState(() {
            _recommendations = buildCards(cachedTexts);
            _loading = false;
          });
        }
        return;
      }
    }

    // Önce boş kartları göster (kullanıcıya feedback için)
    if (mounted) {
      setState(() {
        _recommendations = categories.map((cat) => {
          'icon': cat['icon'],
          'title': cat['title'],
          'description': 'Yükleniyor...',
          'color': cat['color'],
        }).toList();
        _loading = false; // Ana loading'i kapat, kartlar yükleniyor olarak göster
      });
    }

    // 5 kategori için tek bir istek
    final buffer = StringBuffer()
      ..writeln('Aşağıda 5 ayrı kategori için istekler var. Her kategori için, o kategorinin isteğinde belirtilen şekilde cevap hazırla.')
      ..writeln('Cevabını SADECE şu JSON formatında döndür, başka hiçbir açıklama yazma:')
      ..writeln('{"breakfast": "...", "water": "...", "exercise": "...", "sleep": "...", "vegetable": "..."}')
      ..writeln();
    for (final category in categories) {
      buffer
        ..writeln('[${category['key']}]')
        ..writeln(category['prompt'])
        ..writeln();
    }

    List<Map<String, dynamic>> results;
    try {
      final response = await _chatService.sendMessageOrThrow(buffer.toString());
      final texts = _parseRecommendations(response, categories);
      results = buildCards(texts);
      if (texts != null) {
        await _aiCache.set('recommendations', jsonEncode(texts));
      }
    } catch (e) {
      // Hata durumunda varsayılan mesaj
      results = buildCards(null);
    }

    // Öneriler yüklendikten sonra ekranda göster
    if (mounted) {
      setState(() {
        _recommendations = results;
      });
    }
  }

  /// Gemini cevabını (olası ```json işaretleriyle) ayrıştırır.
  /// Parse edilemezse ya da bir alan eksik/boşsa null döner.
  Map<String, String>? _parseRecommendations(
    String raw,
    List<Map<String, dynamic>> categories,
  ) {
    try {
      var clean = raw.replaceAll('```json', '').replaceAll('```', '').trim();
      final start = clean.indexOf('{');
      final end = clean.lastIndexOf('}');
      if (start == -1 || end <= start) return null;
      clean = clean.substring(start, end + 1);
      final decoded = jsonDecode(clean);
      if (decoded is! Map) return null;
      final result = <String, String>{};
      for (final category in categories) {
        final key = category['key'] as String;
        final value = decoded[key];
        if (value is! String || value.trim().isEmpty) return null;
        result[key] = value.trim();
      }
      return result;
    } catch (_) {
      return null;
    }
  }

  String _buildBreakfastPrompt(int? age, int? weight, String gender, String dietType, String allergies, String goal) {
    return '''Beslenme uzmanı olarak, kısa bir kahvaltı önerisi ver:
Yaş:${age ?? '?'} Kilo:${weight ?? '?'}kg Cinsiyet:$gender Diyet:${dietType.isNotEmpty ? dietType : 'Standart'} Alerji:${allergies.isNotEmpty ? allergies : 'Yok'} Hedef:$goal
Maksimum 80 kelime, sadece öneri, Türkçe.''';
  }

  String _buildWaterPrompt(int? weight, String activityLevel) {
    final waterAmount = weight != null ? (weight * 0.033).toStringAsFixed(1) : '2.5';
    final glasses = (double.parse(waterAmount) * 4).round();
    return '''Sağlık uzmanı olarak, kısa su tüketimi önerisi ver:
Kilo:${weight ?? '?'}kg Aktivite:$activityLevel Önerilen:$waterAmount litre (~$glasses bardak)
Maksimum 80 kelime, motivasyonel, Türkçe, sadece öneri.''';
  }

  String _buildExercisePrompt(int? age, String activityLevel, int? weight, String goal) {
    return '''Fitness uzmanı olarak, kısa egzersiz önerisi ver:
Yaş:${age ?? '?'} Aktivite:$activityLevel Kilo:${weight ?? '?'}kg Hedef:$goal
Maksimum 80 kelime, uygulanabilir, Türkçe, sadece öneri.''';
  }

  String _buildSleepPrompt(int? age, String activityLevel) {
    final recommendedSleep = age != null 
        ? (age < 18 ? '8-10' : age < 65 ? '7-9' : '7-8')
        : '7-9';
    return '''Uyku uzmanı olarak, kısa uyku düzeni önerisi ver:
Yaş:${age ?? '?'} Aktivite:$activityLevel Önerilen:$recommendedSleep saat
Maksimum 80 kelime, uygulanabilir, Türkçe, sadece öneri.''';
  }

  String _buildVegetablePrompt(String allergies, String dietType, String goal) {
    return '''Beslenme uzmanı olarak, kısa sebze tüketimi önerisi ver:
Alerji:${allergies.isNotEmpty ? allergies : 'Yok'} Diyet:${dietType.isNotEmpty ? dietType : 'Standart'} Hedef:$goal
Maksimum 80 kelime, alerjileri dikkate al, Türkçe, sadece öneri.''';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Container(
        color: Colors.grey.shade50,
        child: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_error || _recommendations.isEmpty) {
      return Container(
        color: Colors.grey.shade50,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 64, color: Colors.grey.shade400),
              const SizedBox(height: 16),
              Text(
                'Öneriler yüklenemedi',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  color: Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: () => _loadProfileAndGenerateRecommendations(force: true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _mintColor,
                ),
                child: Text(
                  'Tekrar Dene',
                  style: GoogleFonts.poppins(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      color: Colors.grey.shade50,
      child: RefreshIndicator(
        onRefresh: () => _loadProfileAndGenerateRecommendations(force: true),
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _recommendations.length,
          itemBuilder: (context, index) {
            final recommendation = _recommendations[index];
            return RecommendationCard(
              icon: recommendation['icon'] as IconData,
              title: recommendation['title'] as String,
              description: recommendation['description'] as String,
              color: recommendation['color'] as Color,
              mintColor: _mintColor,
            );
          },
        ),
      ),
    );
  }
}

class RecommendationCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final Color color;
  final Color mintColor;

  const RecommendationCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.color,
    required this.mintColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: color,
              size: 28,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  description,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: Colors.black54,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
