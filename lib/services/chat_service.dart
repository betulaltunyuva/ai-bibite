import 'dart:developer' as developer;

import 'gemini_client.dart';

class ChatService {
  final GeminiClient _client = GeminiClient();

  /// Hata durumunda metin döndürmek yerine [GeminiException] fırlatır.
  /// Başarılı yanıtların önbelleğe alınması gereken yerlerde kullanılır.
  Future<String> sendMessageOrThrow(String userMessage) async {
    final data = await _client.generate([
      {
        "parts": [
          {"text": userMessage}
        ]
      }
    ]);
    final candidates = data["candidates"];
    if (candidates is! List || candidates.isEmpty) {
      throw GeminiException('Yapay zekâ isteği başarısız oldu.');
    }
    final text = candidates[0]?["content"]?["parts"]?[0]?["text"];
    if (text is! String || text.trim().isEmpty) {
      throw GeminiException('Yapay zekâ isteği başarısız oldu.');
    }
    return text;
  }

  Future<String> sendMessage(String userMessage) async {
    try {
      final data = await _client.generate([
        {
          "parts": [
            {"text": userMessage}
          ]
        }
      ]);

      // Yanıt kontrolü
      if (data["candidates"] == null || data["candidates"].isEmpty) {
        return "Hata: API'den yanıt alınamadı.";
      }

      return data["candidates"][0]["content"]["parts"][0]["text"];
    } on GeminiException catch (e) {
      developer.log(
        "Chat API Error",
        name: "ChatService",
        error: e,
      );
      return e.message;
    } catch (e) {
      developer.log(
        "Chat API Exception",
        name: "ChatService",
        error: e,
      );
      return "Hata oluştu: $e";
    }
  }
}
