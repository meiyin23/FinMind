import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Base URL for the local FastAPI backend during development.
///
/// - iOS Simulator can reach the host machine via `localhost`.
/// - Android Emulator must use `10.0.2.2` instead of `localhost` to reach
///   the host machine — this is an Android-emulator-specific alias, not a
///   real IP, so it only matters when running on Android.
String get backendBaseUrl {
  if (Platform.isAndroid) {
    return 'http://10.0.2.2:8000';
  }
  return 'http://localhost:8000';
}

class ApiClient {
  final String baseUrl;
  ApiClient({String? baseUrl}) : baseUrl = baseUrl ?? backendBaseUrl;

  Future<Map<String, dynamic>> get(String path, {required String idToken}) async {
    final response = await http.get(
      Uri.parse('$baseUrl$path'),
      headers: {'Authorization': 'Bearer $idToken'},
    );
    if (response.statusCode != 200) {
      throw ApiException(response.statusCode, response.body);
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }
}

class ApiException implements Exception {
  final int statusCode;
  final String body;
  ApiException(this.statusCode, this.body);

  @override
  String toString() => 'ApiException($statusCode): $body';
}
