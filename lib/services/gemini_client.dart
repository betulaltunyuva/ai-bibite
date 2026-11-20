import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

class GeminiException implements Exception {
  final String message;
  GeminiException(this.message);

  @override
  String toString() => message;
}

class GeminiClient {
  Future<Map<String, dynamic>> generate(
      List<Map<String, dynamic>> contents) async {
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'gemini-proxy',
        body: {'contents': contents},
      );
      final data = response.data;
      if (data is Map) {
        return Map<String, dynamic>.from(data);
      }
      throw GeminiException('Yapay zekâ isteği başarısız oldu.');
    } on GeminiException {
      rethrow;
    } on FunctionException catch (e) {
      throw GeminiException(_messageFor(e));
    } on SocketException {
      throw GeminiException('İnternet bağlantını kontrol et.');
    } on TimeoutException {
      throw GeminiException('İnternet bağlantını kontrol et.');
    } catch (e) {
      final s = e.toString();
      if (s.contains('SocketException') ||
          s.contains('ClientException') ||
          s.contains('Failed host lookup')) {
        throw GeminiException('İnternet bağlantını kontrol et.');
      }
      throw GeminiException('Yapay zekâ isteği başarısız oldu.');
    }
  }

  String _messageFor(FunctionException e) {
    final details = e.details;
    final isDailyLimit = details is Map && details['error'] == 'daily_limit';
    switch (e.status) {
      case 401:
        return 'Oturumun sona ermiş, lütfen tekrar giriş yap.';
      case 429:
        return isDailyLimit
            ? 'Bugünkü yapay zekâ kullanım sınırına ulaştın, yarın tekrar dene.'
            : 'Yapay zekâ şu an çok yoğun, birkaç saniye sonra tekrar dene.';
      case 503:
        return 'Yapay zekâ şu an çok yoğun, birkaç saniye sonra tekrar dene.';
      default:
        return 'Yapay zekâ isteği başarısız oldu.';
    }
  }
}
