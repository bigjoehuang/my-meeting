import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/settings_service.dart';
import '../services/api_service.dart';
import '../services/signaling_service.dart';
import '../config/api_config.dart';

/// 设置页面
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _settingsService = SettingsService();
  final _serverUrlController = TextEditingController();
  bool _isLoading = false;
  bool _hasChanges = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _serverUrlController.dispose();
    super.dispose();
  }

  /// 加载设置
  Future<void> _loadSettings() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final serverUrl = await _settingsService.getServerBaseUrl();
      _serverUrlController.text = serverUrl;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('加载设置失败: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  /// 保存设置
  Future<void> _saveSettings() async {
    // 验证 URL 格式
    final serverUrl = _serverUrlController.text.trim();
    if (serverUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('服务器地址不能为空'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (!serverUrl.startsWith('http://') && !serverUrl.startsWith('https://')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('服务器地址必须以 http:// 或 https:// 开头'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final success = await _settingsService.setServerBaseUrl(serverUrl);
      if (success) {
        // 更新 ApiConfig
        ApiConfig.setBaseUrl(serverUrl);

        // 重新初始化 API 服务
        final apiService = Provider.of<ApiService>(context, listen: false);
        apiService.reinitialize();

        // 重新初始化 Signaling 服务
        // 注意：如果当前在会议中，需要提示用户重新连接
        final signalingService = Provider.of<SignalingService>(context, listen: false);
        signalingService.reinitialize();

        setState(() {
          _hasChanges = false;
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('设置已保存'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        throw Exception('保存设置失败');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('保存设置失败: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  /// 重置为默认值
  Future<void> _resetToDefault() async {
    final defaultUrl = _settingsService.getDefaultServerBaseUrl();
    _serverUrlController.text = defaultUrl;
    setState(() {
      _hasChanges = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('设置'),
        actions: [
          if (_hasChanges)
            TextButton(
              onPressed: _isLoading ? null : _saveSettings,
              child: const Text(
                '保存',
                style: TextStyle(color: Colors.white),
              ),
            ),
        ],
      ),
      body: _isLoading && _serverUrlController.text.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 服务器地址设置
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.dns, color: Colors.blue),
                              const SizedBox(width: 8),
                              const Text(
                                '服务器地址',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _serverUrlController,
                            decoration: const InputDecoration(
                              labelText: '服务器地址',
                              hintText: 'http://192.168.0.108:8080',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.link),
                            ),
                            keyboardType: TextInputType.url,
                            enabled: !_isLoading,
                            onChanged: (value) {
                              setState(() {
                                _hasChanges = true;
                              });
                            },
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '提示：在 iPhone 上测试时，需要将 localhost 替换为 Mac 的 IP 地址',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[600],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton.icon(
                                icon: const Icon(Icons.refresh, size: 18),
                                label: const Text('重置为默认'),
                                onPressed: _isLoading ? null : _resetToDefault,
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton.icon(
                                icon: const Icon(Icons.save, size: 18),
                                label: const Text('保存'),
                                onPressed: _isLoading || !_hasChanges
                                    ? null
                                    : _saveSettings,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // 说明信息
                  Card(
                    color: Colors.blue[50],
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.info_outline, color: Colors.blue[700]),
                              const SizedBox(width: 8),
                              Text(
                                '说明',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue[700],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '• 修改服务器地址后，需要重新登录才能生效\n'
                            '• 如果当前在会议中，修改服务器地址后需要重新加入会议\n'
                            '• 获取 Mac IP 地址：在终端运行 ifconfig | grep "inet " | grep -v 127.0.0.1',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.blue[900],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

