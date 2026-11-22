import 'gemini_client.dart';

class RecipeService {
  final GeminiClient _client = GeminiClient();

  /// Sohbet cevabı üretir. Kullanıcı yemek/tarif istemediği sürece (ör. "merhaba")
  /// tarif önermez, yazdığı mesaja göre doğal şekilde yanıt verir.
  /// [history]: bu mesajdan önceki konuşma ({'role': 'user'|'ai', 'text': ...}).
  /// [dailyContext]: bugün tüketilen kalori ve günlük hedef (varsa talimata eklenir).
  Future<String> getRecipeRecommendation({
    required String userMessage,
    required Map<String, dynamic> profileData,
    List<Map<String, String>> history = const [],
    ({int consumed, int target})? dailyContext,
  }) async {
    try {
      // Profil bilgilerinden özet oluştur
      final profileSummary = _buildProfileSummary(profileData);

      // Günlük kalori bilgisi (varsa)
      var dailyLine = '';
      if (dailyContext != null) {
        final remaining = dailyContext.target - dailyContext.consumed;
        final remainingText = remaining >= 0 ? '$remaining kcal' : '0 kcal (hedef aşıldı)';
        dailyLine =
            'Bugün tüketilen: ${dailyContext.consumed} kcal, günlük hedef: ${dailyContext.target} kcal, kalan: $remainingText\n';
      }

      final instruction = '''Sen AI BiBite'sın: samimi, bilgili bir beslenme ve sağlıklı yaşam asistanısın.
Kullanıcının yazdığı mesaja göre Türkçe, doğal ve kısa yanıt ver.
- Selamlaşma, hal hatır, teşekkür, genel sohbet ya da beslenme dışı bir soruysa normal şekilde cevap ver; kesinlikle tarif ya da yemek önerme.
- Beslenme, sağlık, kalori, egzersiz gibi bir soruysa o soruyu cevapla.
- SADECE kullanıcı açıkça yemek, tarif, öğün ya da yiyecek önerisi isterse, profiline uygun bir tarif öner. Tarif şunları içersin: Malzemeler, Hazırlama adımları, Porsiyon bilgisi, Besin değerleri (kalori, protein, karbonhidrat, yağ), Hazırlama süresi.
- Yemek önerirken kalan kaloriyi dikkate al.

$profileSummary$dailyLine
Kullanıcı mesajı: $userMessage''';

      // Önceki konuşmayı (son 8 mesaj) rol sırasına uygun şekilde ekle
      final contents = <Map<String, dynamic>>[];
      void addTurn(String role, String text) {
        if (text.trim().isEmpty) return;
        if (contents.isEmpty && role != 'user') return; // ilk tur kullanıcı olmalı
        if (contents.isNotEmpty && contents.last['role'] == role) {
          // Aynı rol art arda gelirse birleştir
          final parts = contents.last['parts'] as List;
          parts[0] = {'text': '${parts[0]['text']}\n$text'};
        } else {
          contents.add({
            'role': role,
            'parts': [
              {'text': text}
            ]
          });
        }
      }

      final recent = history.length > 8 ? history.sublist(history.length - 8) : history;
      for (final m in recent) {
        addTurn(m['role'] == 'user' ? 'user' : 'model', m['text'] ?? '');
      }
      // Son tur kullanıcıdan olmalı: önceki tur da kullanıcıysa birleşir
      addTurn('user', instruction);

      final data = await _client.generate(contents);

      if (data["candidates"] == null || data["candidates"].isEmpty) {
        return "Hata: API'den yanıt alınamadı.";
      }

      return data["candidates"][0]["content"]["parts"][0]["text"];
    } on GeminiException catch (e) {
      return e.message;
    } catch (e) {
      return "Hata oluştu: $e";
    }
  }

  String _buildProfileSummary(Map<String, dynamic> profileData) {
    final buffer = StringBuffer();
    buffer.writeln("Kullanıcı Profil Bilgileri:");
    
    if (profileData['gender'] != null) {
      buffer.writeln("- Cinsiyet: ${profileData['gender']}");
    }
    if (profileData['age'] != null) {
      buffer.writeln("- Yaş: ${profileData['age']}");
    }
    if (profileData['height'] != null) {
      buffer.writeln("- Boy: ${profileData['height']} cm");
    }
    if (profileData['weight'] != null) {
      buffer.writeln("- Kilo: ${profileData['weight']} kg");
    }
    if (profileData['goal'] != null) {
      buffer.writeln("- Hedef: ${profileData['goal']}");
    }
    if (profileData['activity_level'] != null) {
      buffer.writeln("- Aktivite Düzeyi: ${profileData['activity_level']}");
    }
    if (profileData['allergies'] != null && profileData['allergies'].toString().isNotEmpty) {
      buffer.writeln("- Alerjiler: ${profileData['allergies']}");
    }
    if (profileData['diseases'] != null && profileData['diseases'].toString().isNotEmpty) {
      buffer.writeln("- Hastalıklar: ${profileData['diseases']}");
    }
    if (profileData['diet_type'] != null) {
      buffer.writeln("- Diyet Tipi: ${profileData['diet_type']}");
    }
    
    return buffer.toString();
  }
}


