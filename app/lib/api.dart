import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.message, [this.status]);

  final String message;
  final int? status;

  @override
  String toString() => message;
}

class Api {
  Api({required this.baseUrl, this.token});

  String baseUrl;
  String? token;

  static String defaultUrl() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000'; // the Android emulator's name for your computer
    }
    return 'http://127.0.0.1:8000';
  }

  Future<dynamic> get(String path) => _send('GET', path);
  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body);
  Future<dynamic> put(String path, [Object? body]) => _send('PUT', path, body);
  Future<dynamic> patch(String path, [Object? body]) => _send('PATCH', path, body);
  Future<dynamic> delete(String path) => _send('DELETE', path);
  /// Downloads a file (for example the CSV or Excel export).
  Future<Uint8List> getBytes(String path) async {
    http.Response response;
    try {
      final request = http.Request('GET', Uri.parse('$baseUrl/api$path'));
      if (token != null) request.headers['Authorization'] = 'Token $token';
      final streamed = await request.send().timeout(const Duration(seconds: 30));
      response = await http.Response.fromStream(streamed);
    } catch (_) {
      throw ApiException('Cannot reach the server. Check the server address and your connection.');
    }
    if (response.statusCode >= 400) {
      dynamic data;
      try {
        data = jsonDecode(utf8.decode(response.bodyBytes, allowMalformed: true));
      } catch (_) {
        data = null;
      }
      throw ApiException(_errorText(data, response.statusCode), response.statusCode);
    }
    return response.bodyBytes;
     }
  Future<dynamic> _send(String method, String path, [Object? body]) async {
    http.Response response;
    try {
      final request = http.Request(method, Uri.parse('$baseUrl/api$path'));
      request.headers['Content-Type'] = 'application/json';
      if (token != null) request.headers['Authorization'] = 'Token $token';
      if (body != null) request.body = jsonEncode(body);
      final streamed = await request.send().timeout(const Duration(seconds: 15));
      response = await http.Response.fromStream(streamed);
    } catch (_) {
      throw ApiException('Cannot reach the server. Check the server address and your connection.');
    }

    final text = utf8.decode(response.bodyBytes, allowMalformed: true);
    dynamic data;
    if (text.isNotEmpty) {
      try {
        data = jsonDecode(text);
      } catch (_) {
        data = null;
      }
    }
    if (response.statusCode >= 400) {
      throw ApiException(_errorText(data, response.statusCode), response.statusCode);
    }
    return data;
  }

  static String _errorText(dynamic data, int status) {
    if (data is Map) {
      if (data['detail'] != null) return data['detail'].toString();
      final parts = <String>[];
      data.forEach((key, value) {
        final text = value is List ? value.join(' ') : value.toString();
        parts.add('$key: $text');
      });
      if (parts.isNotEmpty) return parts.join('\n');
    }
    if (status == 401) return 'Please log in again.';
    if (status >= 500) return 'Server error. Try again later.';
    return 'Something went wrong ($status).';
  }
}