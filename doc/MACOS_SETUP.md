# macOS 平台设置指南

## 安装 CocoaPods

CocoaPods 是 macOS/iOS 开发必需的依赖管理工具。

### 方法 1: 使用 gem 安装（推荐）

```bash
sudo gem install cocoapods
```

如果遇到权限问题，可以使用 Homebrew：

### 方法 2: 使用 Homebrew 安装

```bash
brew install cocoapods
```

### 验证安装

```bash
pod --version
```

应该显示版本号，例如：`1.15.2`

## 安装依赖

安装 CocoaPods 后，运行：

```bash
cd frontend
cd macos
pod install
cd ..
```

## 运行应用

```bash
flutter run -d macos
```

## 权限配置

应用已经配置了以下权限：

1. **摄像头权限** (`Info.plist`)
   - `NSCameraUsageDescription`: 需要访问摄像头以进行视频会议

2. **麦克风权限** (`Info.plist`)
   - `NSMicrophoneUsageDescription`: 需要访问麦克风以进行语音通话

3. **网络访问权限** (`DebugProfile.entitlements` 和 `Release.entitlements`)
   - `com.apple.security.network.client`: 允许客户端网络连接

## 首次运行

1. 应用启动时，macOS 会提示请求摄像头和麦克风权限
2. 点击"允许"以授予权限
3. 如果拒绝，可以在"系统设置 > 隐私与安全性"中手动授予权限

## 故障排除

### 问题 1: CocoaPods 安装失败

如果使用 `sudo gem install` 失败，尝试：

```bash
# 使用 Homebrew
brew install cocoapods

# 或者使用用户安装（不需要 sudo）
gem install --user-install cocoapods
export PATH="$HOME/.gem/ruby/$(ruby -e 'puts RUBY_VERSION[/\d+\.\d+/]')/bin:$PATH"
```

### 问题 2: pod install 失败

```bash
cd frontend/macos
pod deintegrate
pod install
```

### 问题 3: 权限被拒绝

1. 打开"系统设置"
2. 进入"隐私与安全性"
3. 找到"摄像头"和"麦克风"
4. 确保应用在列表中并已启用

### 问题 4: 网络连接失败

检查 `lib/config/api_config.dart` 中的服务器地址是否正确：
```dart
static const String baseUrl = 'http://localhost:8080';
```

确保后端服务器正在运行。

## 测试流程

1. **安装 CocoaPods**（如果还没有）
2. **安装依赖**: `cd frontend/macos && pod install`
3. **启动后端**: `cd backend && ./bin/server`
4. **运行应用**: `cd frontend && flutter run -d macos`
5. **测试功能**:
   - 注册/登录
   - 创建会议
   - 测试视频通话

