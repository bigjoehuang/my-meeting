# Flutter 前端应用开发指南

## 项目结构

```
frontend/
├── lib/
│   ├── main.dart                    # 应用入口
│   ├── config/
│   │   └── api_config.dart          # API 配置
│   ├── models/                      # 数据模型
│   │   ├── user.dart
│   │   ├── meeting.dart
│   │   └── message.dart
│   ├── services/                    # 服务层
│   │   ├── api_service.dart         # RESTful API 服务
│   │   ├── auth_service.dart        # 认证服务
│   │   ├── signaling_service.dart   # WebSocket 信令服务
│   │   └── webrtc_service.dart      # WebRTC 服务
│   ├── providers/                   # 状态管理
│   │   ├── auth_provider.dart
│   │   └── meeting_provider.dart
│   └── screens/                     # 界面
│       ├── login_screen.dart
│       ├── register_screen.dart
│       ├── home_screen.dart
│       ├── create_meeting_screen.dart
│       ├── join_meeting_screen.dart
│       └── meeting_screen.dart
└── pubspec.yaml
```

## 功能流程

### 1. 用户认证流程
```
登录/注册 → AuthProvider → ApiService → 后端API → 保存Token → 跳转主页
```

### 2. 创建会议流程
```
创建会议界面 → MeetingProvider → ApiService → 后端API → 
创建会议成功 → 连接WebSocket → 初始化WebRTC → 发送Offer → 进入会议界面
```

### 3. 加入会议流程
```
加入会议界面 → 输入会议ID和邀请码 → MeetingProvider → 
ApiService加入会议 → 连接WebSocket → 初始化WebRTC → 发送Offer → 进入会议界面
```

### 4. 视频会议流程
```
会议界面 → WebRTCService → 获取本地媒体流 → 发送Offer → 
接收Answer → 交换ICE Candidates → 建立连接 → 接收远程流 → 显示视频
```

## 运行和测试

### 1. 启动后端服务器
```bash
cd backend
./bin/server
```

### 2. 运行 Flutter 应用
```bash
cd frontend
flutter run
```

### 3. 测试流程
1. 注册/登录用户
2. 创建会议
3. 在另一个设备/浏览器加入会议
4. 测试视频通话
5. 测试聊天功能

## 配置说明

修改 `lib/config/api_config.dart` 中的服务器地址：
```dart
static const String baseUrl = 'http://localhost:8080';
static const String wsBaseUrl = 'ws://localhost:8080/signaling/ws';
```

## 注意事项

1. **权限**: 确保应用有摄像头和麦克风权限
2. **网络**: 确保设备可以访问后端服务器
3. **WebRTC**: 某些平台可能需要 HTTPS 才能使用 WebRTC
4. **测试**: 建议使用真实设备测试，模拟器可能不支持摄像头

