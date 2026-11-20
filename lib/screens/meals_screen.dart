import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../services/gemini_vision_service.dart';
import '../services/supabase_helper.dart';
import '../theme/meals_theme.dart';
import '../theme/app_colors.dart';

class MealsScreen extends StatefulWidget {
  const MealsScreen({super.key});

  @override
  State<MealsScreen> createState() => _MealsScreenState();
}

class _MealsScreenState extends State<MealsScreen> with WidgetsBindingObserver {
  final supabase = Supabase.instance.client;
  final SupabaseHelper _supabaseHelper = SupabaseHelper();
  final ImagePicker _imagePicker = ImagePicker();
  final GeminiVisionService _geminiService = GeminiVisionService();
  
  String? _userId;
  late String _today;
  
  // Öğün verileri
  Map<String, MealData> _meals = {
    'sabah': MealData(),
    'ogle': MealData(),
    'aksam': MealData(),
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _userId = supabase.auth.currentUser?.id;
    _today = DateFormat("yyyy-MM-dd").format(DateTime.now());
    // Öğünleri kesinlikle yükle
    _loadMeals();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // Uygulama foreground'a geldiğinde öğünleri yükle
    if (state == AppLifecycleState.resumed) {
      print('_MealsScreenState: App resumed, loading meals');
      _loadMeals();
    }
  }

  bool _isLoadingMeals = false;
  
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Tarih değişimini kontrol et
    final currentDate = DateFormat("yyyy-MM-dd").format(DateTime.now());
    if (currentDate != _today) {
      // Tarih değişti - öğünleri temizle ve yükle
      _today = currentDate;
      if (mounted) {
        setState(() {
          _meals = {
            'sabah': MealData(),
            'ogle': MealData(),
            'aksam': MealData(),
          };
        });
      }
    }
    // Her durumda öğünleri yükle (ekran her görünür olduğunda)
    // Ama sadece zaten yüklenmiyorsa
    if (!_isLoadingMeals) {
      _loadMeals();
    }
  }

  Future<void> _loadMeals() async {
    // Zaten yükleniyorsa tekrar yükleme
    if (_isLoadingMeals) {
      print('_loadMeals: Already loading, skipping...');
      return;
    }
    
    _isLoadingMeals = true;
    
    // userId kontrolü - eğer null ise tekrar dene
    if (_userId == null) {
      _userId = supabase.auth.currentUser?.id;
      if (_userId == null) {
        print('_loadMeals: userId is null, cannot load meals');
        _isLoadingMeals = false;
        return;
      }
    }

    // Tarih güncelle
    _today = DateFormat("yyyy-MM-dd").format(DateTime.now());

    try {
      print('_loadMeals: Starting - userId: $_userId, date: $_today');
      
      // public.daily_meals tablosundan SADECE bugünün verilerini yükle
      final result = await supabase
          .from('daily_meals')
          .select()
          .eq('user_id', _userId!)
          .eq('date', _today);

      print('_loadMeals: Query executed, result type: ${result.runtimeType}, length: ${result.length}');

      // Veritabanından gelen verilerle öğünleri başlat
      final updatedMeals = <String, MealData>{
        'sabah': MealData(),
        'ogle': MealData(),
        'aksam': MealData(),
      };
      
      // Sonuç boş değilse işle
      if (result.isNotEmpty) {
        print('_loadMeals: Found ${result.length} meals in database');
        
        for (var meal in result) {
          final mealType = meal['meal_type'] as String?;
          print('_loadMeals: Processing meal - type: $mealType, id: ${meal['id']}');
          print('_loadMeals: Raw meal data: $meal');
          
          if (mealType != null && updatedMeals.containsKey(mealType)) {
            // image_url'i farklı şekillerde kontrol et
            final imageUrlRaw = meal['image_url'];
            final imageUrl = imageUrlRaw is String ? imageUrlRaw : (imageUrlRaw?.toString());
            print('_loadMeals: image_url raw: $imageUrlRaw, processed: $imageUrl');
            
            updatedMeals[mealType] = MealData(
              imagePath: imageUrl,
              description: meal['description'] as String?,
              calories: (meal['calorie'] as num?)?.toInt() ?? 0,
              mealId: meal['id'] as String?,
            );
            print('_loadMeals: Loaded $mealType - calories: ${updatedMeals[mealType]?.calories}, imagePath: ${updatedMeals[mealType]?.imagePath}, hasImage: ${updatedMeals[mealType]?.imagePath != null && updatedMeals[mealType]!.imagePath!.isNotEmpty}');
          }
        }
      } else {
        print('_loadMeals: No meals found in database for user $_userId on date $_today');
      }
      
      // Veritabanından yüklenen verilerle state'i KESINLIKLE güncelle
      if (mounted) {
        print('_loadMeals: Before setState - current state: sabah=${_meals['sabah']?.calories}, aksam=${_meals['aksam']?.calories}');
        print('_loadMeals: updatedMeals before setState - sabah imagePath: ${updatedMeals['sabah']?.imagePath}, aksam imagePath: ${updatedMeals['aksam']?.imagePath}');
        setState(() {
          _meals = Map<String, MealData>.from(updatedMeals);
        });
        print('_loadMeals: After setState - new state: sabah=${_meals['sabah']?.calories}, aksam=${_meals['aksam']?.calories}');
        print('_loadMeals: State updated successfully with ${updatedMeals.length} meal types');
        print('_loadMeals: State contents - sabah: ${_meals['sabah']?.calories} cal, ogle: ${_meals['ogle']?.calories} cal, aksam: ${_meals['aksam']?.calories} cal');
        print('_loadMeals: State contents - sabah imagePath: ${_meals['sabah']?.imagePath}, aksam imagePath: ${_meals['aksam']?.imagePath}');
        print('_loadMeals: State contents - sabah hasImage: ${_meals['sabah']?.imagePath != null && _meals['sabah']!.imagePath!.isNotEmpty}, aksam hasImage: ${_meals['aksam']?.imagePath != null && _meals['aksam']!.imagePath!.isNotEmpty}');
      } else {
        print('_loadMeals: Widget not mounted, cannot update state');
      }
    } catch (e, stackTrace) {
      print('_loadMeals: ERROR - $e');
      print('_loadMeals: Stack trace: $stackTrace');
      // Hata olsa bile boş öğünlerle state'i güncelle
      if (mounted) {
        setState(() {
          _meals = {
            'sabah': MealData(),
            'ogle': MealData(),
            'aksam': MealData(),
          };
        });
      }
    } finally {
      _isLoadingMeals = false;
    }
  }

  Future<void> _addMealPhoto(String mealType) async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );

      if (image == null) return;

      final imageFile = File(image.path);

      // Resmi hemen Supabase Storage'a yükle
      String? imageUrl;
      try {
        final fileName = '${_userId}_${mealType}_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final path = 'meal_images/$fileName';

        print('_addMealPhoto: Uploading image to storage - path: $path');
        await supabase.storage.from('meal_images').upload(path, imageFile);
        imageUrl = supabase.storage.from('meal_images').getPublicUrl(path);
        print('_addMealPhoto: Image uploaded successfully - URL: $imageUrl');
      } catch (e) {
        print('_addMealPhoto: Image upload error: $e');
        // Storage upload başarısız olursa kullanıcıya hata göster ve işlemi durdur
        if (mounted) {
          String errorMessage = 'Fotoğraf yüklenirken hata oluştu.';
          if (e.toString().contains('Bucket not found')) {
            errorMessage = 'Storage bucket bulunamadı. Lütfen Supabase Storage\'da "meal_images" bucket\'ını oluşturun.';
          } else if (e.toString().contains('row-level security policy') || e.toString().contains('403') || e.toString().contains('Unauthorized')) {
            errorMessage = 'Yetkilendirme hatası. Lütfen Supabase Storage\'da "meal_images" bucket\'ı için RLS politikalarını ayarlayın.';
          } else {
            errorMessage = 'Fotoğraf yüklenirken hata: ${e.toString()}';
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errorMessage),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 6),
            ),
          );
        }
        // Storage upload başarısız olursa devam etme
        return;
      }

      // imageUrl boş ise devam etme
      if (imageUrl.isEmpty) {
        print('_addMealPhoto: imageUrl is null or empty, cannot save');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Fotoğraf URL alınamadı. Lütfen tekrar deneyin.'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      // Veritabanına kaydet (kalori 0 - sonra güncellenecek)
      String? mealId = _meals[mealType]?.mealId;
      if (mealId == null) {
        // Yeni kayıt oluştur
        final mealData = <String, dynamic>{
          'user_id': _userId!,
          'date': _today,
          'meal_type': mealType,
          'calorie': 0,
          'image_url': imageUrl, // imageUrl kesinlikle null değil
          if (_meals[mealType]?.description != null && _meals[mealType]!.description!.isNotEmpty)
            'description': _meals[mealType]!.description,
        };

        print('_addMealPhoto: Inserting meal data with image_url: $imageUrl');
        final result = await _supabaseHelper.executeWithRetry(
          operation: () => supabase.from('daily_meals').insert(mealData).select(),
          silent: false,
        );

        if (result.isNotEmpty) {
          mealId = result[0]['id'] as String?;
          print('_addMealPhoto: Meal inserted successfully - mealId: $mealId');
        } else {
          print('_addMealPhoto: Meal insert failed - result is empty');
        }
      } else {
        // Mevcut kaydı güncelle (sadece image_url)
        print('_addMealPhoto: Updating meal with image_url: $imageUrl, mealId: $mealId');
        await _supabaseHelper.executeWithRetry(
          operation: () => supabase
              .from('daily_meals')
              .update({'image_url': imageUrl}) // imageUrl kesinlikle null değil
              .eq('id', mealId!),
          silent: false, // Hataları göster
        );
        print('_addMealPhoto: Meal updated successfully');
      }

      setState(() {
        _meals[mealType] = MealData(
          imagePath: imageUrl ?? image.path, // URL varsa URL, yoksa local path
          description: _meals[mealType]?.description,
          calories: _meals[mealType]?.calories ?? 0,
          mealId: mealId,
        );
      });

      // Kalori hesapla (kalori değerini güncelleyecek)
      await _calculateCalories(mealType, imageFile);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Fotoğraf seçilirken hata: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _takeMealPhoto(String mealType) async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
      );

      if (image == null) return;

      final imageFile = File(image.path);

      // Resmi hemen Supabase Storage'a yükle
      String? imageUrl;
      try {
        final fileName = '${_userId}_${mealType}_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final path = 'meal_images/$fileName';

        print('_addMealPhoto: Uploading image to storage - path: $path');
        await supabase.storage.from('meal_images').upload(path, imageFile);
        imageUrl = supabase.storage.from('meal_images').getPublicUrl(path);
        print('_addMealPhoto: Image uploaded successfully - URL: $imageUrl');
      } catch (e) {
        print('_addMealPhoto: Image upload error: $e');
        // Storage upload başarısız olursa kullanıcıya hata göster ve işlemi durdur
        if (mounted) {
          String errorMessage = 'Fotoğraf yüklenirken hata oluştu.';
          if (e.toString().contains('Bucket not found')) {
            errorMessage = 'Storage bucket bulunamadı. Lütfen Supabase Storage\'da "meal_images" bucket\'ını oluşturun.';
          } else if (e.toString().contains('row-level security policy') || e.toString().contains('403') || e.toString().contains('Unauthorized')) {
            errorMessage = 'Yetkilendirme hatası. Lütfen Supabase Storage\'da "meal_images" bucket\'ı için RLS politikalarını ayarlayın.';
          } else {
            errorMessage = 'Fotoğraf yüklenirken hata: ${e.toString()}';
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errorMessage),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 6),
            ),
          );
        }
        // Storage upload başarısız olursa devam etme
        return;
      }

      // imageUrl boş ise devam etme
      if (imageUrl.isEmpty) {
        print('_addMealPhoto: imageUrl is null or empty, cannot save');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Fotoğraf URL alınamadı. Lütfen tekrar deneyin.'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      // Veritabanına kaydet (kalori 0 - sonra güncellenecek)
      String? mealId = _meals[mealType]?.mealId;
      if (mealId == null) {
        // Yeni kayıt oluştur
        final mealData = <String, dynamic>{
          'user_id': _userId!,
          'date': _today,
          'meal_type': mealType,
          'calorie': 0,
          'image_url': imageUrl, // imageUrl kesinlikle null değil
          if (_meals[mealType]?.description != null && _meals[mealType]!.description!.isNotEmpty)
            'description': _meals[mealType]!.description,
        };

        print('_addMealPhoto: Inserting meal data with image_url: $imageUrl');
        final result = await _supabaseHelper.executeWithRetry(
          operation: () => supabase.from('daily_meals').insert(mealData).select(),
          silent: false,
        );

        if (result.isNotEmpty) {
          mealId = result[0]['id'] as String?;
          print('_addMealPhoto: Meal inserted successfully - mealId: $mealId');
        } else {
          print('_addMealPhoto: Meal insert failed - result is empty');
        }
      } else {
        // Mevcut kaydı güncelle (sadece image_url)
        print('_addMealPhoto: Updating meal with image_url: $imageUrl, mealId: $mealId');
        await _supabaseHelper.executeWithRetry(
          operation: () => supabase
              .from('daily_meals')
              .update({'image_url': imageUrl}) // imageUrl kesinlikle null değil
              .eq('id', mealId!),
          silent: false, // Hataları göster
        );
        print('_addMealPhoto: Meal updated successfully');
      }

      setState(() {
        _meals[mealType] = MealData(
          imagePath: imageUrl ?? image.path, // URL varsa URL, yoksa local path
          description: _meals[mealType]?.description,
          calories: _meals[mealType]?.calories ?? 0,
          mealId: mealId,
        );
      });

      // Kalori hesapla (kalori değerini güncelleyecek)
      await _calculateCalories(mealType, imageFile);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Fotoğraf çekilirken hata: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _calculateCalories(String mealType, File imageFile) async {
    if (_userId == null) return;

    try {
      // Loading göster
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                ),
                SizedBox(width: 12),
                Text('Kalori hesaplanıyor...'),
              ],
            ),
            duration: Duration(seconds: 30),
          ),
        );
      }

      // Gemini API ile analiz
      final analysis = await _geminiService.analyzeFoodImage(imageFile);
      final calories = (analysis['calories'] as num?)?.toInt() ?? 0;

      // Sadece kalori değerini güncelle (image_url zaten kaydedilmiş)
      if (_meals[mealType]?.mealId != null) {
        await _supabaseHelper.executeWithRetry(
          operation: () => supabase
              .from('daily_meals')
              .update({'calorie': calories})
              .eq('id', _meals[mealType]!.mealId!),
          silent: false,
        );
      }

      setState(() {
        _meals[mealType] = MealData(
          imagePath: _meals[mealType]?.imagePath, // Mevcut imagePath'i koru
          description: _meals[mealType]?.description,
          calories: calories,
          mealId: _meals[mealType]?.mealId,
        );
      });

      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Kalori hesaplandı: $calories kcal (Tahmini)'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Kalori hesaplanırken hata: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _deleteMealPhoto(String mealType) async {
    if (_userId == null) return;

    // Onay iste
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Fotoğrafı Sil',
          style: GoogleFonts.inter(
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Text(
          'Bu fotoğrafı silmek istediğinize emin misiniz?',
          style: GoogleFonts.inter(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'İptal',
              style: GoogleFonts.inter(
                color: Colors.grey,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Sil',
              style: GoogleFonts.inter(
                color: Colors.red,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      // Eğer veritabanında kayıt varsa sil
      if (_meals[mealType]?.mealId != null) {
        await _supabaseHelper.executeWithRetry(
          operation: () => supabase
              .from('daily_meals')
              .delete()
              .eq('id', _meals[mealType]!.mealId!),
          silent: true,
        );
      }

      // Local state'i temizle
      setState(() {
        _meals[mealType] = MealData(
          imagePath: null,
          description: _meals[mealType]?.description,
          calories: 0,
          mealId: null,
        );
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Fotoğraf silindi',
              style: GoogleFonts.inter(),
            ),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Fotoğraf silinirken hata: $e',
              style: GoogleFonts.inter(),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _saveDescription(String mealType, String description) async {
    if (_userId == null) return;

    try {
      if (_meals[mealType]?.mealId != null) {
        // description sütunu varsa güncelle, yoksa hata verme
        final updateData = <String, dynamic>{};
        if (description.isNotEmpty) {
          updateData['description'] = description;
        }
        
        if (updateData.isNotEmpty) {
          await _supabaseHelper.executeWithRetry(
            operation: () => supabase
                .from('daily_meals')
                .update(updateData)
                .eq('id', _meals[mealType]!.mealId!),
            silent: true,
          );
        }
      }
    } catch (e) {
      // description sütunu yoksa sessizce devam et
      print('Description save error (ignored if column does not exist): $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalCalories =
        _meals.values.fold<int>(0, (sum, m) => sum + m.calories);
    final titleColor = AppColors.getPrimaryText(context);
    final subtitleColor = AppColors.getSecondaryText(context);

    return Scaffold(
      backgroundColor: AppColors.getBackground(context),
      appBar: AppBar(
        backgroundColor: AppColors.getBackground(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: titleColor, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Öğünler',
              style: GoogleFonts.inter(
                fontSize: 30,
                fontWeight: FontWeight.w800,
                color: titleColor,
                letterSpacing: -0.8,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Bugün öğünlerini fotoğrafla, kalorini takip et.',
              style: GoogleFonts.inter(fontSize: 14, color: subtitleColor),
            ),
            const SizedBox(height: 20),

            // Günlük toplam
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              decoration: BoxDecoration(
                color: AppColors.getCardBackground(context),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.getBorderDivider(context)),
                boxShadow: isDark ? null : [MealsTheme.softShadow],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: MealsTheme.primary.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.local_fire_department_rounded,
                        color: MealsTheme.primary, size: 24),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bugün toplam',
                          style: GoogleFonts.inter(fontSize: 13, color: subtitleColor),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$totalCalories kcal',
                          style: GoogleFonts.inter(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: titleColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 15, color: subtitleColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Kalori değerleri tahminidir ve yaklaşık değerlerdir.',
                    style: GoogleFonts.inter(fontSize: 12, color: subtitleColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),

            _buildMealCard(context, 'Sabah', 'sabah', Icons.wb_sunny_rounded, MealsTheme.accentMorning),
            const SizedBox(height: 32),
            _buildMealCard(context, 'Öğle', 'ogle', Icons.restaurant_menu_rounded, MealsTheme.accentLunch),
            const SizedBox(height: 32),
            _buildMealCard(context, 'Akşam', 'aksam', Icons.dinner_dining_rounded, MealsTheme.accentDinner),
          ],
        ),
      ),
    );
  }

  Widget _buildPhotoSection(String mealType, MealData? meal, bool hasPhoto) {
    final imagePath = meal?.imagePath;
    final actuallyHasPhoto = imagePath != null && imagePath.isNotEmpty;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const double photoHeight = 220;

    Widget errorBox() => Container(
          color: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFF1F1F1),
          child: const Center(
            child: Icon(Icons.broken_image_outlined, size: 40, color: Colors.grey),
          ),
        );

    // Fotoğraf yoksa placeholder
    if (!actuallyHasPhoto || meal == null) {
      return InkWell(
        onTap: () => _addMealPhoto(mealType),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          height: photoHeight,
          width: double.infinity,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFF7F7F7),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.getBorderDivider(context)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_a_photo_outlined,
                  size: 38, color: AppColors.getSecondaryText(context)),
              const SizedBox(height: 12),
              Text(
                'Fotoğraf ekle',
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.getPrimaryText(context),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Yemeğini kaydet',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: AppColors.getSecondaryText(context),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final isNetworkImage = imagePath.startsWith('http');

    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: photoHeight,
            width: double.infinity,
            child: isNetworkImage
                ? Image.network(
                    imagePath,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => errorBox(),
                  )
                : Image.file(
                    File(imagePath),
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => errorBox(),
                  ),
          ),
        ),
        Positioned(
          top: 12,
          right: 12,
          child: GestureDetector(
            onTap: () => _deleteMealPhoto(mealType),
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [MealsTheme.softShadow],
              ),
              child: const Icon(
                Icons.delete_outline_rounded,
                color: Color(0xFF222222),
                size: 20,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMealCard(
    BuildContext context,
    String title,
    String mealType,
    IconData icon,
    Color accentColor,
  ) {
    final meal = _meals[mealType];
    final hasPhoto = meal != null &&
        meal.imagePath != null &&
        meal.imagePath!.isNotEmpty;
    final calories = meal?.calories ?? 0;
    final titleColor = AppColors.getPrimaryText(context);
    final subtitleColor = AppColors.getSecondaryText(context);
    final borderColor = AppColors.getBorderDivider(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Başlık satırı
        Row(
          children: [
            Icon(icon, color: titleColor, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: titleColor,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: calories > 0
                    ? MealsTheme.primary.withOpacity(0.1)
                    : borderColor.withOpacity(0.6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                calories > 0 ? '$calories kcal' : 'Henüz eklenmedi',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: calories > 0 ? MealsTheme.primary : subtitleColor,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        _buildPhotoSection(mealType, meal, hasPhoto),
        const SizedBox(height: 14),

        // Fotoğraf butonları
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => _takeMealPhoto(mealType),
                icon: const Icon(Icons.camera_alt_rounded, size: 18),
                label: const Text('Fotoğraf Çek'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: MealsTheme.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _addMealPhoto(mealType),
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: const Text('Galeriden Seç'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: titleColor,
                  side: BorderSide(color: titleColor.withOpacity(0.85)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Açıklama
        TextFormField(
          key: ValueKey('desc_${mealType}_${meal?.mealId}'),
          initialValue: meal?.description ?? '',
          onChanged: (value) {
            setState(() {
              _meals[mealType] = MealData(
                imagePath: meal?.imagePath,
                description: value.isEmpty ? null : value,
                calories: meal?.calories ?? 0,
                mealId: meal?.mealId,
              );
            });
            // Debounce ile kaydet
            Future.delayed(const Duration(milliseconds: 500), () {
              _saveDescription(mealType, value);
            });
          },
          maxLines: 2,
          style: GoogleFonts.inter(fontSize: 14, color: titleColor),
          decoration: InputDecoration(
            hintText: 'Not ekle (örn: ev yapımı, dışarıda yedim)',
            hintStyle: GoogleFonts.inter(
              fontSize: 14,
              color: subtitleColor.withOpacity(0.8),
            ),
            contentPadding: const EdgeInsets.all(16),
          ),
        ),
        const SizedBox(height: 28),
        Divider(color: borderColor, height: 1),
      ],
    );
  }
}

class MealData {
  final String? imagePath;
  final String? description;
  final int calories;
  final String? mealId;

  MealData({
    this.imagePath,
    this.description,
    this.calories = 0,
    this.mealId,
  });
}

