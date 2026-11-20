import 'dart:developer' as developer;

import 'gemini_client.dart';

class ChatService {
  final GeminiClient _client = GeminiClient();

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
