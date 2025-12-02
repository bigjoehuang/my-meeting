# iOS 测试指南

## 准备工作

### 1. 配置 API 地址

由于 iPhone 和 Mac 不在同一设备上，需要将 API 地址从 `localhost` 改为 Mac 的 IP 地址。

**方法 1：修改配置文件（推荐用于开发）**

编辑 `lib/config/api_config.dart`，将 `localhost` 替换为你的 Mac IP 地址：

```dart
// 将 localhost 替换为你的 Mac IP 地址（例如：192.168.0.108）
static const String baseUrl = 'http://192.168.0.108:8080';
static const String wsBaseUrl = 'ws://192.168.0.108:8080/signaling/ws';
```

**方法 2：使用环境变量（推荐用于生产）**

可以通过环境变量或配置文件来动态设置 API 地址。

### 2. 确保 Mac 和 iPhone 在同一网络

- Mac 和 iPhone 必须连接到同一个 Wi-Fi 网络
- 确保 Mac 的防火墙允许 8080 端口的连接

### 3. 启动后端服务器

在 Mac 上启动后端服务器：

```bash
cd backend
go run cmd/server/main.go
```

或者使用已编译的二进制文件：

```bash
cd backend
./bin/server
```

## 在 iPhone 上运行应用

### 方法 1：使用 Xcode（推荐）

1. 打开 Xcode：
   ```bash
   cd frontend
   open ios/Runner.xcworkspace
   ```

2. 在 Xcode 中：
   - 选择你的 iPhone 作为运行目标
   - 点击运行按钮（或按 `Cmd + R`）
   - 首次运行需要在 iPhone 上信任开发者证书

### 方法 2：使用 Flutter 命令行

1. 连接 iPhone 到 Mac（通过 USB 或无线调试）

2. 查看可用设备：
   ```bash
   flutter devices
   ```

3. 运行应用：
   ```bash
   cd frontend
   flutter run -d <device-id>
   ```

### 方法 3：构建并安装

1. 构建 iOS 应用：
   ```bash
   cd frontend
   flutter build ios
   ```

2. 在 Xcode 中打开项目并安装到 iPhone

## 权限配置

应用已配置以下权限：

- **相机权限**：用于视频会议
- **麦克风权限**：用于语音通话
- **网络权限**：用于 API 和 WebSocket 连接

首次使用时，iPhone 会提示用户授权这些权限。

## 测试步骤

1. **启动后端服务器**（在 Mac 上）
   ```bash
   cd backend
   go run cmd/server/main.go
   ```

2. **修改 API 配置**（在 `lib/config/api_config.dart` 中）
   - 将 `localhost` 替换为 Mac 的 IP 地址

3. **在 iPhone 上运行应用**

4. **测试流程**：
   - 注册/登录账号
   - 创建会议
   - 在 Mac 上使用另一个账号加入会议
   - 测试视频和音频功能
   - 测试聊天功能

## 常见问题

### 1. 无法连接到服务器

**问题**：应用显示连接错误

**解决方案**：
- 检查 Mac 和 iPhone 是否在同一 Wi-Fi 网络
- 检查 Mac 的 IP 地址是否正确
- 检查后端服务器是否正在运行
- 检查 Mac 防火墙设置

### 2. 无法获取相机/麦克风权限

**问题**：应用无法访问相机或麦克风

**解决方案**：
- 在 iPhone 设置 > 隐私与安全性 > 相机/麦克风 中，确保应用有权限
- 重新安装应用

### 3. WebSocket 连接失败

**问题**：WebSocket 连接失败

**解决方案**：
- 确保 API 配置中的 WebSocket URL 使用 `ws://` 而不是 `http://`
- 检查后端 WebSocket 服务是否正常运行
- 检查网络连接

### 4. 编译错误

**问题**：Xcode 编译错误

**解决方案**：
- 运行 `cd frontend/ios && pod install` 安装 CocoaPods 依赖
- 清理构建：`flutter clean && flutter pub get`
- 在 Xcode 中清理构建文件夹（Product > Clean Build Folder）

## 获取 Mac IP 地址

在 Mac 终端运行：

```bash
ifconfig | grep "inet " | grep -v 127.0.0.1
```

或者：

```bash
ipconfig getifaddr en0
```

## 注意事项

1. **开发环境**：使用 Mac IP 地址仅适用于开发和测试
2. **生产环境**：生产环境应使用域名和 HTTPS/WSS
3. **网络稳定性**：确保 Wi-Fi 连接稳定，避免频繁断开
4. **性能**：在真实设备上测试比模拟器更准确

## 下一步

- 配置 HTTPS/WSS 支持
- 使用环境变量管理不同环境的配置
- 配置域名和 SSL 证书（生产环境）

