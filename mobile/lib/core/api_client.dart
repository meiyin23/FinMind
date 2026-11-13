import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

const _prodBackendUrl =
    'https://finmind-api-337028333564.asia-southeast1.run.app';

/// Release builds (TestFlight/App Store) always hit the deployed Cloud Run
/// backend, reachable from any network. Debug builds still hit the dev
/// machine directly, so local development is unaffected.
String get backendBaseUrl {
  if (kReleaseMode) {
    return _prodBackendUrl;
  }
  if (Platform.isAndroid) {
    return 'http://10.0.2.2:8000';
  }
  return 'http://MacBook-Air-6.local:8000';
}

/// Retries a backend call once after a short delay if it fails in a way
/// that's consistent with Cloud Run cold-starting a scaled-to-zero
/// instance (a 503, or a lower-level network/socket failure while the
/// container was still booting) — not for ordinary application errors
/// (401/422/500), which a retry wouldn't fix.
Future<T> _withColdStartRetry<T>(Future<T> Function() attempt) async {
  try {
    return await attempt();
  } on ApiException catch (e) {
    if (e.statusCode != 503) rethrow;
  } on SocketException {
    // retry below
  } on HttpException {
    // retry below
  } on http.ClientException {
    // retry below
  }
  await Future.delayed(const Duration(seconds: 3));
  try {
    return await attempt();
  } on SocketException {
    throw NetworkException();
  } on HttpException {
    throw NetworkException();
  } on http.ClientException {
    throw NetworkException();
  }
}

class NetworkException implements Exception {
  final String message;
  NetworkException([
    this.message = 'No internet connection. Please check your network and try again.',
  ]);

  @override
  String toString() => message;
}

class ApiClient {
  final String baseUrl;
  ApiClient({String? baseUrl}) : baseUrl = baseUrl ?? backendBaseUrl;

  Future<Map<String, dynamic>> get(
    String path, {
    required String idToken,
  }) {
    return _withColdStartRetry(() async {
      final response = await http.get(
        Uri.parse('$baseUrl$path'),
        headers: {'Authorization': 'Bearer $idToken'},
      );
      if (response.statusCode != 200) {
        throw ApiException(response.statusCode, response.body);
      }
      return jsonDecode(response.body) as Map<String, dynamic>;
    });
  }

  Future<Map<String, dynamic>> post(
    String path, {
    required String idToken,
    required Map<String, dynamic> body,
  }) {
    return _withColdStartRetry(() async {
      final response = await http.post(
        Uri.parse('$baseUrl$path'),
        headers: {
          'Authorization': 'Bearer $idToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      );
      if (response.statusCode != 200) {
        throw ApiException(response.statusCode, response.body);
      }
      return jsonDecode(response.body) as Map<String, dynamic>;
    });
  }

  Future<Map<String, dynamic>> delete(
    String path, {
    required String idToken,
  }) {
    return _withColdStartRetry(() async {
      final response = await http.delete(
        Uri.parse('$baseUrl$path'),
        headers: {'Authorization': 'Bearer $idToken'},
      );
      if (response.statusCode != 200) {
        throw ApiException(response.statusCode, response.body);
      }
      return jsonDecode(response.body) as Map<String, dynamic>;
    });
  }

  Future<Map<String, dynamic>> postFile(
    String path, {
    required String idToken,
    required List<int> fileBytes,
    required String filename,
    Map<String, String> fields = const {},
  }) {
    return _withColdStartRetry(() async {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl$path'),
      )
        ..headers['Authorization'] = 'Bearer $idToken'
        ..fields.addAll(fields)
        ..files.add(
          http.MultipartFile.fromBytes('file', fileBytes, filename: filename),
        );
      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode != 200) {
        throw ApiException(response.statusCode, response.body);
      }
      return jsonDecode(response.body) as Map<String, dynamic>;
    });
  }

  Future<Map<String, dynamic>> postFiles(
    String path, {
    required String idToken,
    required List<(List<int> bytes, String filename)> files,
    Map<String, String> fields = const {},
  }) {
    return _withColdStartRetry(() async {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl$path'),
      )
        ..headers['Authorization'] = 'Bearer $idToken'
        ..fields.addAll(fields);
      for (final (bytes, filename) in files) {
        request.files.add(
          http.MultipartFile.fromBytes('files', bytes, filename: filename),
        );
      }
      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode != 200) {
        throw ApiException(response.statusCode, response.body);
      }
      return jsonDecode(response.body) as Map<String, dynamic>;
    });
  }
}

class ApiException implements Exception {
  final int statusCode;
  final String body;
  ApiException(this.statusCode, this.body);

  String? get detail {
    try {
      return (jsonDecode(body) as Map<String, dynamic>)['detail'] as String?;
    } catch (_) {
      return null;
    }
  }

  @override
  String toString() => 'ApiException($statusCode): $body';
}
