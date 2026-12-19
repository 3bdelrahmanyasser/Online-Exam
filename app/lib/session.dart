import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

class Session extends ChangeNotifier {
  final Api api = Api(baseUrl: Api.defaultUrl());
  Map<String, dynamic>? user;
  bool loading = true;

  bool get loggedIn => user != null;
  String get role => (user?['role'] as String?) ?? '';
  String get displayName {
    final name = (user?['name'] as String?) ?? '';
    return name.isNotEmpty ? name : ((user?['email'] as String?) ?? '');
  }

  /// Runs when the app opens: restores the saved server address and token.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    api.baseUrl = prefs.getString('baseUrl') ?? Api.defaultUrl();
    api.token = prefs.getString('token');
    if (api.token != null) {
      try {
        user = Map<String, dynamic>.from(await api.get('/auth/me/') as Map);
      } on ApiException catch (e) {
        if (e.status == 401) await _forget();
      }
    }
    loading = false;
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    final data = await api.post('/auth/login/', {'email': email, 'password': password}) as Map;
    api.token = data['token'] as String;
    user = Map<String, dynamic>.from(data['user'] as Map);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('token', api.token!);
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await api.post('/auth/logout/');
    } catch (_) {}
    await _forget();
  }

  /// Used when the server says the token is no longer valid.
  Future<void> expire() => _forget();

  Future<void> setBaseUrl(String value) async {
    var url = value.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (url.isEmpty) url = Api.defaultUrl();
    if (!url.startsWith('http')) url = 'http://$url';
    api.baseUrl = url;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('baseUrl', url);
    notifyListeners();
  }

  Future<void> _forget() async {
    api.token = null;
    user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    notifyListeners();
  }
}