# Flutter 前端开发指南

## 📱 项目概述

这是一个基于 Flutter 开发的视频会议应用前端，与 Go 后端通过 RESTful API 和 WebSocket 进行通信。

## 🏗️ 项目结构

```
frontend/lib/
├── config/
│   └── api_config.dart          # API 配置
├── models/
│   ├── user.dart                # 用户模型
│   ├── meeting.dart             # 会议模型
│   └── message.dart             # 消息模型
├── services/
│   ├── api_service.dart         # RESTful API 服务
│   ├── auth_service.dart        # 认证服务
│   ├── signaling_service.dart   # WebSocket 信令服务
│   └── webrtc_service.dart      # WebRTC 服务
├── providers/
│   ├── auth_provider.dart       # 认证状态管理
│   └── meeting_provider.dart    # 会议状态管理
├── screens/
│   ├── login_screen.dart        # 登录界面
│   ├── register_screen.dart     # 注册界面
│   ├── home_screen.dart         # 主页
│   ├── create_meeting_screen.dart # 创建会议
│   ├── join_meeting_screen.dart  # 加入会议
│   └── meeting_screen.dart      # 会议界面
└── main.dart                    # 应用入口
```

## 🔧 技术栈

- **Flutter**: 跨平台 UI 框架
- **Provider**: 状态管理
- **Dio**: HTTP 客户端
- **web_socket_channel**: WebSocket 客户端
- **flutter_webrtc**: WebRTC 支持
- **shared_preferences**: 本地存储

## 🚀 快速开始

### 1. 安装依赖

```bash
cd frontend
flutter pub get
```

### 2. 配置后端地址

编辑 `lib/config/api_config.dart`:

```dart
static const String baseUrl = 'http://localhost:8080';
static const String apiBaseUrl = '$baseUrl/api/v1';
static const String wsBaseUrl = 'ws://localhost:8080/signaling/ws';
```

**注意**: 
- 如果使用 Android 模拟器，使用 `10.0.2.2` 代替 `localhost`
- 如果使用 iOS 模拟器，使用 `localhost` 或 `127.0.0.1`
- 如果使用真机，使用电脑的局域网 IP 地址

### 3. 运行应用

```bash
# 检查设备
flutter devices

# 运行应用
flutter run
```

## 📋 功能流程

### 1. 用户认证流程

```
启动应用
  ↓
检查本地 token
  ↓
有 token → 主页
无 token → 登录页
  ↓
登录/注册
  ↓
保存 token
  ↓
进入主页
```

### 2. 创建会议流程

```
主页 → 创建会议
  ↓
填写会议信息
  ↓
调用 API 创建会议
  ↓
连接 WebSocket
  ↓
初始化 WebRTC
  ↓
获取本地媒体流
  ↓
创建并发送 offer
  ↓
进入会议界面
```

### 3. 加入会议流程

```
主页 → 加入会议
  ↓
输入会议ID和邀请码
  ↓
调用 API 加入会议
  ↓
获取会议信息
  ↓
连接 WebSocket
  ↓
初始化 WebRTC
  ↓
获取本地媒体流
  ↓
创建并发送 offer
  ↓
进入会议界面
```

### 4. WebRTC 连接流程

```
客户端发送 offer
  ↓
服务器接收 offer
  ↓
服务器创建 answer
  ↓
服务器发送 answer
  ↓
客户端设置远程描述
  ↓
交换 ICE candidates
  ↓
连接建立
  ↓
开始传输媒体流
```

## 🐛 调试指南

### 1. 检查后端服务

确保后端服务正在运行：

```bash
# 检查后端是否运行
curl http://localhost:8080/api/v1/users/register -X POST \
  -H "Content-Type: application/json" \
  -d '{"username":"test","email":"test@test.com","password":"test123","nickname":"Test"}'
```

### 2. 检查网络连接

**Android 模拟器**:
- 使用 `10.0.2.2` 代替 `localhost`
- 确保防火墙允许连接

**iOS 模拟器**:
- 使用 `localhost` 或 `127.0.0.1`
- 确保端口 8080 未被占用

**真机**:
- 使用电脑的局域网 IP（如 `192.168.1.100`）
- 确保手机和电脑在同一网络
- 确保防火墙允许连接

### 3. 查看日志

```bash
# Flutter 日志
flutter run --verbose

# 查看特定日志
flutter logs | grep "WebSocket\|WebRTC\|Error"
```

### 4. 常见问题

#### 问题 1: 无法连接到后端

**症状**: 登录/注册失败，显示网络错误

**解决方案**:
1. 检查后端服务是否运行
2. 检查 API 地址配置是否正确
3. 检查防火墙设置
4. Android 模拟器使用 `10.0.2.2`

#### 问题 2: WebSocket 连接失败

**症状**: 无法加入会议，WebSocket 连接错误

**解决方案**:
1. 检查 WebSocket URL 配置
2. 检查 JWT token 是否有效
3. 检查后端 WebSocket 服务是否运行
4. 查看后端日志

#### 问题 3: 无法获取摄像头/麦克风权限

**症状**: 视频/音频无法显示

**解决方案**:
1. 检查应用权限设置
2. Android: 在 `AndroidManifest.xml` 中添加权限
3. iOS: 在 `Info.plist` 中添加权限说明
4. 真机上手动授予权限

#### 问题 4: 看不到其他参与者的视频

**症状**: 只能看到自己的视频

**解决方案**:
1. 检查 WebRTC 连接是否建立
2. 检查 ICE candidates 是否交换成功
3. 检查 STUN/TURN 服务器配置
4. 查看网络连接状态

## 📝 测试步骤

### 1. 基础功能测试

1. **用户注册**
   - 打开应用
   - 点击"注册"
   - 填写信息并注册
   - 验证自动登录

2. **用户登录**
   - 退出登录
   - 使用注册的账号登录
   - 验证登录成功

3. **创建会议**
   - 点击"创建会议"
   - 填写会议信息
   - 创建会议
   - 验证进入会议界面

4. **加入会议**
   - 在另一个设备/模拟器上登录
   - 获取会议ID和邀请码
   - 加入会议
   - 验证进入会议界面

### 2. 视频会议测试

1. **单用户测试**
   - 创建会议
   - 验证能看到自己的视频
   - 验证音频/视频控制按钮工作

2. **多用户测试**
   - 两个设备同时加入会议
   - 验证能看到对方的视频
   - 验证音频/视频控制同步
   - 验证聊天功能

3. **网络测试**
   - 测试在不同网络环境下的连接
   - 测试网络断开重连
   - 测试弱网环境

### 3. 功能测试清单

- [ ] 用户注册
- [ ] 用户登录
- [ ] 用户登出
- [ ] 创建会议
- [ ] 加入会议
- [ ] 离开会议
- [ ] 视频显示（本地）
- [ ] 视频显示（远程）
- [ ] 音频控制（静音/取消静音）
- [ ] 视频控制（开启/关闭）
- [ ] 摄像头切换
- [ ] 聊天功能
- [ ] 参与者列表（如果有）

## 🔍 调试技巧

### 1. 使用 Flutter DevTools

```bash
# 启动 DevTools
flutter pub global activate devtools
flutter pub global run devtools
```

### 2. 添加调试日志

在关键位置添加 `print` 语句：

```dart
print('WebSocket 连接: $url');
print('收到消息: ${message.type}');
print('WebRTC 状态: ${peerConnection.connectionState}');
```

### 3. 检查网络请求

使用 Dio 拦截器查看请求：

```dart
_dio.interceptors.add(LogInterceptor(
  requestBody: true,
  responseBody: true,
));
```

### 4. WebRTC 调试

```dart
// 检查连接状态
peerConnection.onConnectionState = (state) {
  print('连接状态: $state');
};

// 检查 ICE 状态
peerConnection.onIceConnectionState = (state) {
  print('ICE 状态: $state');
};
```

## 📱 平台特定配置

### Android

在 `android/app/src/main/AndroidManifest.xml` 中添加权限：

```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.CAMERA"/>
<uses-permission android:name="android.permission.RECORD_AUDIO"/>
<uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS"/>
```

### iOS

在 `ios/Runner/Info.plist` 中添加权限说明：

```xml
<key>NSCameraUsageDescription</key>
<string>需要访问摄像头进行视频会议</string>
<key>NSMicrophoneUsageDescription</key>
<string>需要访问麦克风进行语音通话</string>
```

## 🚨 已知问题和限制

1. **平台支持**:
   - ✅ Android (测试通过)
   - ✅ iOS (需要测试)
   - ⚠️ Web (部分功能可能不支持)
   - ⚠️ Desktop (未测试)

2. **网络要求**:
   - 需要稳定的网络连接
   - 建议使用 WiFi
   - 移动网络可能影响视频质量

3. **性能考虑**:
   - 多人会议时可能影响性能
   - 建议限制同时显示的视频数量

## 📚 参考资源

- [Flutter 官方文档](https://flutter.dev/docs)
- [flutter_webrtc 文档](https://pub.dev/packages/flutter_webrtc)
- [WebRTC 官方文档](https://webrtc.org/)
- [Provider 文档](https://pub.dev/packages/provider)

## 🆘 获取帮助

如果遇到问题：

1. 查看后端日志
2. 查看 Flutter 日志
3. 检查网络连接
4. 检查权限设置
5. 查看本文档的常见问题部分

---

**最后更新**: 2025-11-29

