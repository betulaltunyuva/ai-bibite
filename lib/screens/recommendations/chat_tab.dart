import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/recipe_service.dart';
import '../../services/supabase_helper.dart';
import '../../services/daily_calorie_service.dart';
import '../../theme/app_colors.dart';
import 'ingredient_picker_sheet.dart';

class ChatTab extends StatefulWidget {
  const ChatTab({super.key});

  @override
  State<ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends State<ChatTab> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final RecipeService _recipeService = RecipeService();
  final SupabaseHelper _supabaseHelper = SupabaseHelper();
  final supabase = Supabase.instance.client;
  final Color _mintColor = const Color(0xFF2E7D32);

  List<Map<String, String>> _messages = [];
  bool _loading = false;
  bool _loadingMessages = false;
  Map<String, dynamic>? _profileData;
  final DailyCalorieService _calorieService = DailyCalorieService();
  ({int consumed, int target})? _daily; // Bugünkü kalori bilgisi (yüklenemezse null)
  final Set<int> _savedRecipeIndexes = {}; // Kaydedilen tarif mesajlarının indeksleri

  @override
  void initState() {
    super.initState();
    // ChatPage açıldığında initState() içinde loadChatMessages() çalıştır
    _loadProfile();
    loadChatMessages();
    _refreshDaily();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Bugünkü kalori bilgisini yeniler (sadece Supabase okuması, Gemini değil).
  Future<void> _refreshDaily() async {
    try {
      final today = await _calorieService.getToday();
      if (mounted) setState(() => _daily = today);
    } catch (_) {
      // Veri yüklenemezse şerit görünmez
      if (mounted) setState(() => _daily = null);
    }
  }

  String _fmt(int n) {
    final s = n.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return n < 0 ? '-$buf' : buf.toString();
  }

  Future<void> _openIngredientPicker() async {
    if (_loading) return;
    if (_profileData == null) await _loadProfile();
    if (!mounted) return;

    final raw = _profileData?['allergies'];
    final allergies = raw is List ? raw.join(', ') : (raw?.toString() ?? '');

    final message = await showIngredientPickerSheet(
      context,
      userId: supabase.auth.currentUser?.id,
      allergies: allergies,
    );
    if (message != null && mounted) {
      _sendMessage(preset: message);
    }
  }

  Future<void> _loadProfile() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      final result = await _supabaseHelper.executeQuerySilent(
        () => supabase
            .from('profiles')
            .select()
            .eq('id', user.id)
            .maybeSingle(),
      );

      if (result != null && mounted) {
        setState(() {
          _profileData = Map<String, dynamic>.from(result);
        });
      }
    } catch (e) {
      // Sessiz hata yönetimi
    }
  }

  /// ChatPage açıldığında Supabase'den tüm mesajları yükle
  /// Local listeyi sıfırlayıp sadece Supabase'den gelen mesajları göster
  /// Sohbetin en altına kaydırır (yerleşim tamamlandıktan sonra).
  void _scrollToBottom({bool animate = false}) {
    void go() {
      if (!mounted || !_scrollController.hasClients) return;
      final max = _scrollController.position.maxScrollExtent;
      if (animate) {
        _scrollController.animateTo(
          max,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      } else {
        _scrollController.jumpTo(max);
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      go();
      // Uzun mesajların yerleşimi bittikten sonra bir kez daha düzelt
      WidgetsBinding.instance.addPostFrameCallback((_) => go());
    });
  }

  Future<void> loadChatMessages() async {
    // Eğer zaten yükleme yapılıyorsa, tekrar başlatma
    if (_loadingMessages) return;

    setState(() {
      _loadingMessages = true;
      _messages = []; // Local listeyi sıfırla
    });

    try {
      final user = supabase.auth.currentUser;
      if (user == null) {
        if (mounted) {
          setState(() {
            _messages = [];
            _loadingMessages = false;
          });
        }
        return;
      }

      // Supabase.from('chat_messages')
      //   .select('*')
      //   .eq('user_id', currentUser.id)
      //   .order('created_at', ascending: true)
      final result = await _supabaseHelper.executeQuerySilent(
        () => supabase
            .from('chat_messages')
            .select('*')
            .eq('user_id', user.id)
            .order('created_at', ascending: true),
      );

      if (mounted) {
        if (result != null) {
          // Gelen sonuçları local mesaj listesine ekle
          final List<Map<String, String>> loadedMessages = [];
          for (var msg in result) {
            loadedMessages.add({
              'role': msg['role']?.toString() ?? 'user',
              'text': msg['message']?.toString() ?? '',
            });
          }

          // setState() ile UI'yi güncelle
          setState(() {
            _messages = loadedMessages;
            _loadingMessages = false;
          });
          _scrollToBottom();
        } else {
          // Veri yoksa boş liste
          setState(() {
            _messages = [];
            _loadingMessages = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _messages = [];
          _loadingMessages = false;
        });
      }
    }
  }

  /// Supabase chat_messages tablosuna mesaj kaydeden fonksiyon
  /// user_id: currentUser.id
  /// role: "user" veya "assistant"
  /// message: gönderilen içerik
  Future<void> saveChatMessage(String role, String message) async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      // Mesajı Supabase'e kaydet
      await _supabaseHelper.executeWithRetry(
        operation: () => supabase
            .from('chat_messages')
            .insert({
              'user_id': user.id,
              'role': role, // "user" veya "assistant"
              'message': message,
              'created_at': DateTime.now().toIso8601String(),
            }),
        silent: true,
      );
    } catch (e) {
      // Sessiz hata yönetimi - mesaj kaydedilemese bile ekranda gösterilmeye devam eder
    }
  }

  /// Sohbeti sil butonu için deleteAllMessages fonksiyonu
  /// Supabase.from('chat_messages').delete().eq('user_id', currentUser.id)
  /// UI listesini temizle
  Future<void> deleteAllMessages() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      // Supabase.from('chat_messages').delete().eq('user_id', currentUser.id)
      await _supabaseHelper.executeWithRetry(
        operation: () => supabase
            .from('chat_messages')
            .delete()
            .eq('user_id', user.id),
        silent: false,
      );

      if (mounted) {
        // UI listesini temizle
        setState(() {
          _messages = [];
          _savedRecipeIndexes.clear();
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Sohbet temizlendi'),
            backgroundColor: _mintColor,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Sohbet silinirken bir hata oluştu: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Future<void> _sendMessage({String? preset}) async {
    final text = (preset ?? _messageController.text).trim();
    if (text.isEmpty || _loading) return;

    // Kullanıcı mesaj yazınca:
    // 1. Mesajı ekranda göster
    final userMessage = {"role": "user", "text": text};
    setState(() {
      _messages.add(userMessage);
      _loading = true;
    });
    if (preset == null) _messageController.clear(); // hızlı mesajlarda yazılan taslak korunur
    _scrollToBottom(animate: true);

    // 2. Aynı anda saveChatMessage() ile Supabase'e kaydet
    await saveChatMessage('user', text);

    try {
      if (_profileData == null) {
        await _loadProfile();
      }

      // Mevcut mesaj hariç önceki konuşma (bağlam için)
      final history = _messages.length > 1
          ? _messages.sublist(0, _messages.length - 1)
          : <Map<String, String>>[];

      // Gönderimden hemen önce günlük kalori bilgisini yenile (sadece Supabase)
      await _refreshDaily();

      final response = await _recipeService.getRecipeRecommendation(
        userMessage: text,
        profileData: _profileData ?? {},
        history: history,
        dailyContext: _daily,
      );

      if (mounted) {
        // Yapay zeka mesajı oluşturunca:
        // 3. Mesajı ekranda göster
        setState(() {
          _messages.add({"role": "ai", "text": response});
          _loading = false;
        });
        _scrollToBottom(animate: true);

        // 4. Supabase'e kaydet
        await saveChatMessage('assistant', response);
      }
    } catch (e) {
      if (mounted) {
        final errorMessage = "Bir hata oluştu. Lütfen tekrar deneyin.";
        setState(() {
          _messages.add({
            "role": "ai",
            "text": errorMessage
          });
          _loading = false;
        });
        // Hata mesajını da kaydet
        await saveChatMessage('assistant', errorMessage);
      }
    }
  }

  Future<void> _confirmDeleteChat() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Sohbeti Sil',
          style: GoogleFonts.inter(fontWeight: FontWeight.w600),
        ),
        content: Text(
          'Tüm sohbet geçmişini silmek istediğinize emin misiniz?',
          style: GoogleFonts.inter(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('İptal', style: GoogleFonts.inter()),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(
              'Sil',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await deleteAllMessages();
    }
  }

  Widget _buildDailyStrip() {
    final d = _daily!;
    final remaining = d.target - d.consumed;
    final tail = remaining >= 0
        ? 'kalan ${_fmt(remaining)} kcal'
        : 'hedefi ${_fmt(-remaining)} kcal aştın';
    final over = remaining < 0;
    final color = over ? Colors.orange.shade700 : AppColors.primaryGreen;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        border: Border(
          bottom: BorderSide(color: color.withOpacity(0.2)),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.local_fire_department_rounded, size: 16, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              'Bugün ${_fmt(d.consumed)} / ${_fmt(d.target)} kcal · $tail',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.getPrimaryText(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
    final prompts = <String>[
      'Kahvaltı öner',
      'Kalan kaloriye uygun akşam yemeği',
      'Elimdekilerle tarif',
      'Sağlıklı atıştırmalık',
    ];

    return Align(
      alignment: Alignment.bottomCenter,
      child: SingleChildScrollView(
        reverse: true,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Bugün ne yemek istersin?',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.getPrimaryText(context),
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: prompts.map((label) {
                final isIngredients = label == 'Elimdekilerle tarif';
                return Material(
                  color: AppColors.getCardBackground(context),
                  shape: StadiumBorder(
                    side: BorderSide(color: AppColors.primaryGreen.withOpacity(0.45)),
                  ),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: _loading
                        ? null
                        : () => isIngredients
                            ? _openIngredientPicker()
                            : _sendMessage(preset: label),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isIngredients) ...[
                            Icon(Icons.kitchen_rounded,
                                size: 16, color: AppColors.primaryGreen),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(
                              label,
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryGreen,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  /// Yanıt gerçekten bir yemek tarifi mi? (Malzeme + hazırlanış bölümleri aranır.)
  bool _looksLikeRecipe(String text) {
    final t = text.toLowerCase().replaceAll('ı', 'i');
    final hasIngredients = t.contains('malzeme');
    final hasSteps = t.contains('hazirlan') ||
        t.contains('yapilis') ||
        t.contains('yapim') ||
        t.contains('adim') ||
        RegExp(r'^\s*1[\.\)]\s', multiLine: true).hasMatch(t);
    return hasIngredients && hasSteps;
  }

  Widget _buildSaveRecipeCard(int index, String recipeText) {
    final saved = _savedRecipeIndexes.contains(index);
    return Container(
      margin: const EdgeInsets.fromLTRB(4, 0, 4, 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _mintColor.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              saved ? 'Tarif kaydedildi' : 'Tarifi kaydetmek ister misiniz?',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ),
          const SizedBox(width: 12),
          saved
              ? Icon(Icons.check_circle, color: _mintColor)
              : ElevatedButton(
                  onPressed: () async {
                    final success = await saveRecipe('AI Tarif Önerisi', recipeText, '');
                    if (!mounted) return;
                    if (success) setState(() => _savedRecipeIndexes.add(index));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(success
                            ? 'Tarif kaydedildi!'
                            : 'Tarif kaydedilemedi. Lütfen tekrar deneyin.'),
                        backgroundColor: success ? _mintColor : Colors.red,
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _mintColor,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Kaydet',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
        ],
      ),
    );
  }

  Future<bool> saveRecipe(String title, String ingredients, String instructions) async {
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;

      if (userId == null) {
        return false;
      }

      await Supabase.instance.client
          .from('saved_recipes')
          .insert({
            'user_id': userId,
            'title': title,
            'ingredients': ingredients,
            'instructions': instructions,
            'created_at': DateTime.now().toIso8601String(),
          });

      return true;
    } catch (e) {
      return false;
    }
  }

  // Mesaj içeriğinde ikonlar için kelime-ikon eşleştirmesi
  Map<String, dynamic>? _getIconForWord(String word) {
    final lowerWord = word.toLowerCase();
    
    if (lowerWord.contains('yemek') || lowerWord.contains('tarif') || 
        lowerWord.contains('beslenme') || lowerWord.contains('öğün') || 
        lowerWord.contains('kalori') || lowerWord.contains('yemek') ||
        lowerWord.contains('somon') || lowerWord.contains('brokoli') ||
        lowerWord.contains('kinoa') || lowerWord.contains('malzeme') ||
        lowerWord.contains('ıspanak') || lowerWord.contains('limon')) {
      return {'icon': Icons.restaurant_menu, 'color': _mintColor};
    } else if (lowerWord.contains('su') || lowerWord.contains('su iç')) {
      return {'icon': Icons.water_drop, 'color': Colors.blue};
    } else if (lowerWord.contains('spor') || lowerWord.contains('egzersiz') ||
               lowerWord.contains('antrenman') || lowerWord.contains('fitness')) {
      return {'icon': Icons.fitness_center, 'color': Colors.orange};
    } else if (lowerWord.contains('sağlık') || lowerWord.contains('sağlıklı') ||
               lowerWord.contains('vitamin') || lowerWord.contains('mineral') ||
               lowerWord.contains('kalsiyum') || lowerWord.contains('d vitamini')) {
      return {'icon': Icons.favorite, 'color': Colors.red};
    } else if (lowerWord.contains('uyku') || lowerWord.contains('dinlenme')) {
      return {'icon': Icons.bedtime, 'color': Colors.indigo};
    } else if (lowerWord.contains('protein') || lowerWord.contains('karbonhidrat') ||
               lowerWord.contains('yağ') || lowerWord.contains('makro')) {
      return {'icon': Icons.analytics, 'color': Colors.purple};
    } else if (lowerWord.contains('öneri') || lowerWord.contains('tavsiye') ||
               lowerWord.contains('öner')) {
      return {'icon': Icons.lightbulb, 'color': Colors.amber};
    } else if (lowerWord.contains('tansiyon') || lowerWord.contains('sodyum') ||
               lowerWord.contains('potasyum')) {
      return {'icon': Icons.favorite, 'color': Colors.red};
    } else if (lowerWord.contains('kemik') || lowerWord.contains('kalsiyum')) {
      return {'icon': Icons.health_and_safety, 'color': Colors.green};
    }
    return null;
  }

  // AI mesajına uygun ikon ekle ve içerikte de ikonlar göster
  Widget _buildAIMessage(String text) {
    // Mesaj başlığı için ikon belirle
    IconData headerIcon;
    Color headerIconColor;

    final lowerText = text.toLowerCase();

    if (lowerText.contains('yemek') || lowerText.contains('tarif') || 
        lowerText.contains('beslenme') || lowerText.contains('öğün') || 
        lowerText.contains('kalori')) {
      headerIcon = Icons.restaurant_menu;
      headerIconColor = _mintColor;
    } else if (lowerText.contains('su') || lowerText.contains('su iç')) {
      headerIcon = Icons.water_drop;
      headerIconColor = Colors.blue;
    } else if (lowerText.contains('spor') || lowerText.contains('egzersiz') ||
               lowerText.contains('antrenman') || lowerText.contains('fitness')) {
      headerIcon = Icons.fitness_center;
      headerIconColor = Colors.orange;
    } else if (lowerText.contains('sağlık') || lowerText.contains('sağlıklı') ||
               lowerText.contains('vitamin') || lowerText.contains('mineral')) {
      headerIcon = Icons.favorite;
      headerIconColor = Colors.red;
    } else if (lowerText.contains('uyku') || lowerText.contains('dinlenme')) {
      headerIcon = Icons.bedtime;
      headerIconColor = Colors.indigo;
    } else if (lowerText.contains('protein') || lowerText.contains('karbonhidrat') ||
               lowerText.contains('yağ') || lowerText.contains('makro')) {
      headerIcon = Icons.analytics;
      headerIconColor = Colors.purple;
    } else if (lowerText.contains('öneri') || lowerText.contains('tavsiye') ||
               lowerText.contains('öner')) {
      headerIcon = Icons.lightbulb;
      headerIconColor = Colors.amber;
    } else {
      headerIcon = Icons.psychology;
      headerIconColor = _mintColor;
    }

    // Mesaj içeriğini parse et ve ikonlar ekle
    final textSpans = _parseTextWithIcons(text);

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: headerIconColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            headerIcon,
            size: 18,
            color: headerIconColor,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: RichText(
            text: TextSpan(
              style: GoogleFonts.inter(
                fontSize: 14,
                color: Colors.black87,
                height: 1.5,
              ),
              children: textSpans,
            ),
          ),
        ),
      ],
    );
  }

  // Metni parse edip sadece önemli yerlerde ikonlar ekle (çok az ikon)
  List<InlineSpan> _parseTextWithIcons(String text) {
    final spans = <InlineSpan>[];
    
    // Sadece çok önemli kelimeler için ikon ekle (çok az ikon olacak şekilde)
    // Sadece anahtar kelimeler: kahvaltı/öğle/akşam, kemik sağlığı, tansiyon, süt alerjisi
    final importantPatterns = [
      RegExp(r'\b(kahvaltı|öğle yemeği|akşam yemeği)\b', caseSensitive: false),
      RegExp(r'\b(kemik sağlığı)\b', caseSensitive: false),
      RegExp(r'\b(tansiyon)\b', caseSensitive: false),
      RegExp(r'\b(süt alerjisi)\b', caseSensitive: false),
    ];
    
    int lastIndex = 0;
    final matches = <Match>[];
    
    // Tüm önemli eşleşmeleri bul
    for (var pattern in importantPatterns) {
      final patternMatches = pattern.allMatches(text);
      matches.addAll(patternMatches);
    }
    
    // Eşleşmeleri pozisyona göre sırala
    matches.sort((a, b) => a.start.compareTo(b.start));
    
    // Her eşleşme için sadece bir kez ikon ekle
    final addedPositions = <int>{};
    
    for (var match in matches) {
      // Aynı pozisyona birden fazla ikon ekleme
      if (addedPositions.contains(match.start)) continue;
      
      // Önceki metni ekle
      if (match.start > lastIndex) {
        spans.add(TextSpan(text: text.substring(lastIndex, match.start)));
      }
      
      // İkon ekle (sadece önemli kelimeler için)
      final matchedText = match.group(0) ?? '';
      final iconData = _getIconForWord(matchedText);
      
      if (iconData != null) {
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Icon(
              iconData['icon'] as IconData,
              size: 16,
              color: iconData['color'] as Color,
            ),
          ),
        ));
        addedPositions.add(match.start);
      }
      
      // Eşleşen metni ekle
      spans.add(TextSpan(text: matchedText));
      lastIndex = match.end;
    }
    
    // Kalan metni ekle
    if (lastIndex < text.length) {
      spans.add(TextSpan(text: text.substring(lastIndex)));
    }
    
    // Eğer hiç eşleşme yoksa, sadece metni döndür
    if (spans.isEmpty) {
      return [TextSpan(text: text)];
    }
    
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Container(
      color: AppColors.getBackground(context),
      child: Column(
        children: [
          // Günün kalori bilgi şeridi
          if (_daily != null) _buildDailyStrip(),

          // Sade üst çubuk: tarif kısayolu + sohbeti sil
          if (_messages.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: AppColors.getBorderDivider(context)),
                ),
              ),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(22),
                        onTap: _loading ? null : _openIngredientPicker,
                        child: Ink(
                          padding: const EdgeInsets.fromLTRB(10, 7, 14, 7),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: _loading
                                  ? [
                                      AppColors.primaryGreen.withOpacity(0.5),
                                      AppColors.primaryGreen.withOpacity(0.4),
                                    ]
                                  : [
                                      AppColors.primaryGreen,
                                      Color.lerp(AppColors.primaryGreen, Colors.black, 0.2)!,
                                    ],
                            ),
                            borderRadius: BorderRadius.circular(22),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primaryGreen.withOpacity(0.28),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.22),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.kitchen_rounded,
                                    size: 16, color: Colors.white),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Elimdekilerle tarif',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.chevron_right_rounded,
                                  size: 18, color: Colors.white),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Sohbeti sil',
                    onPressed: _confirmDeleteChat,
                    icon: Icon(Icons.delete_outline_rounded,
                        size: 22, color: AppColors.getSecondaryText(context)),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _loadingMessages
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? _buildQuickActions()
                    : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      if (index < _messages.length) {
                        final msg = _messages[index];
                        final isUser = msg["role"] == "user";

                        final bubble = Align(
                          alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.of(context).size.width * 0.82,
                            ),
                            decoration: BoxDecoration(
                              color: isUser ? AppColors.primaryGreen : Colors.white,
                              borderRadius: BorderRadius.only(
                                topLeft: const Radius.circular(18),
                                topRight: const Radius.circular(18),
                                bottomLeft: Radius.circular(isUser ? 18 : 4),
                                bottomRight: Radius.circular(isUser ? 4 : 18),
                              ),
                              border: isUser
                                  ? null
                                  : Border.all(color: AppColors.getBorderDivider(context)),
                            ),
                            child: isUser
                                ? Text(
                                    msg["text"] ?? '',
                                    style: GoogleFonts.inter(
                                      fontSize: 14,
                                      color: Colors.white,
                                      height: 1.5,
                                    ),
                                  )
                                : _buildAIMessage(msg["text"] ?? ''),
                          ),
                        );
                        if (isUser || !_looksLikeRecipe(msg["text"] ?? '')) {
                          return bubble;
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [bubble, _buildSaveRecipeCard(index, msg["text"] ?? '')],
                        );
                      }
                      return const SizedBox.shrink();
                    },
                  ),
          ),
          if (_loading)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.primaryGreen,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Yazıyor…',
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      color: AppColors.getSecondaryText(context),
                    ),
                  ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: AppColors.getCardBackground(context),
              border: Border(
                top: BorderSide(color: AppColors.getBorderDivider(context)),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    decoration: InputDecoration(
                      hintText: 'Bir şey yaz…',
                      hintStyle: GoogleFonts.inter(
                        fontSize: 14,
                        color: AppColors.getSecondaryText(context),
                      ),
                      filled: true,
                      fillColor: AppColors.getBackground(context),
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide(
                          color: AppColors.primaryGreen.withOpacity(0.5),
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                    ),
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      color: AppColors.getPrimaryText(context),
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 8),
                Material(
                  color: _loading
                      ? AppColors.primaryGreen.withOpacity(0.5)
                      : AppColors.primaryGreen,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _loading ? null : () => _sendMessage(),
                    child: const SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(Icons.arrow_upward_rounded, color: Colors.white),
                    ),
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
