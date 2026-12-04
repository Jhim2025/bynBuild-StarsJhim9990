import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models.dart';

class AppStore {
  static const FlutterSecureStorage _secure = FlutterSecureStorage();
  static const String _tokenKey = 'github_token';
  static const String _loginKey = 'github_login';
  static const String _repoKey = 'repo_name';
  static const String _buildsKey = 'builds';

  static Future<String?> readToken() => _secure.read(key: _tokenKey);

  static Future<void> saveToken(String token, String login) async {
    await _secure.write(key: _tokenKey, value: token);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_loginKey, login);
  }

  static Future<void> clearToken() async {
    await _secure.delete(key: _tokenKey);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_loginKey);
  }

  static Future<String?> readLogin() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_loginKey);
  }

  static Future<String> readRepoName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_repoKey) ?? 'apkbuilder-projects';
  }

  static Future<void> saveRepoName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_repoKey, name);
  }

  static Future<List<BuildRecord>> readBuilds() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_buildsKey) ?? <String>[];
    return raw
        .map((e) => BuildRecord.fromJson(jsonDecode(e) as Map<String, dynamic>))
        .toList();
  }

  static Future<void> saveBuild(BuildRecord record) async {
    final list = await readBuilds();
    final index = list.indexWhere((r) => r.id == record.id);
    if (index >= 0) {
      list[index] = record;
    } else {
      list.insert(0, record);
    }
    final prefs = await SharedPreferences.getInstance();
    final encoded = list.take(30).map((r) => jsonEncode(r.toJson())).toList();
    await prefs.setStringList(_buildsKey, encoded);
  }
}
