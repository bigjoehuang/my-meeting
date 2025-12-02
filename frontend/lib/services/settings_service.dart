import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import '../config/api_config.dart';

/// 设置服务类
/// 负责管理应用设置（如服务器地址等）
class SettingsService {
  static const String _keyServerBaseUrl = 'server_base_url';

  /// 获取服务器基础地址
  Future<String> getServerBaseUrl() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_keyServerBaseUrl) ?? ApiConfig.defaultBaseUrl;
    } catch (e) {
      debugPrint('获取服务器地址失败: $e');
      return ApiConfig.defaultBaseUrl;
    }
  }

  /// 设置服务器基础地址
  Future<bool> setServerBaseUrl(String baseUrl) async {
    try {
      // 验证 URL 格式
      if (!baseUrl.startsWith('http://') && !baseUrl.startsWith('https://')) {
        throw Exception('服务器地址必须以 http:// 或 https:// 开头');
      }
      
      // 移除末尾的斜杠
      baseUrl = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
      
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setString(_keyServerBaseUrl, baseUrl);
    } catch (e) {
      debugPrint('设置服务器地址失败: $e');
      return false;
    }
  }

  /// 重置为默认服务器地址
  Future<bool> resetToDefault() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setString(_keyServerBaseUrl, ApiConfig.defaultBaseUrl);
    } catch (e) {
      debugPrint('重置服务器地址失败: $e');
      return false;
    }
  }

  /// 获取默认服务器地址
  String getDefaultServerBaseUrl() {
    return ApiConfig.defaultBaseUrl;
  }
}

