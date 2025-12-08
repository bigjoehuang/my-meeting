# macOS 麦克风权限配置指南

## 问题说明

如果应用还没有出现在"系统设置 > 隐私与安全性 > 麦克风"列表中，这是因为应用还没有请求过麦克风权限。在 macOS 上，应用只有在首次调用 `getUserMedia` 时才会触发系统权限请求。

## 解决方案

### 方法 1：通过加入会议触发权限请求（推荐）

1. **启动应用**
   ```bash
   cd frontend
   flutter run -d macos
   ```

2. **登录并加入会议**
   - 登录应用
   - 创建会议或加入现有会议
   - 当应用尝试获取麦克风时，系统会自动弹出权限请求对话框

3. **允许权限**
   - 在弹出的对话框中点击"允许"
   - 应用将出现在系统设置的麦克风权限列表中

### 方法 2：手动添加权限（如果方法 1 无效）

如果系统没有自动弹出权限请求，可以手动添加：

1. **打开系统设置**
   - 点击 Apple 菜单 > 系统设置
   - 或使用 Spotlight 搜索"系统设置"

2. **进入隐私与安全性**
   - 在左侧边栏中找到"隐私与安全性"
   - 点击"麦克风"

3. **添加应用**
   - 点击锁图标（左下角）并输入管理员密码
   - 点击"+"按钮
   - 导航到应用位置：
     ```
     ~/Library/Developer/Xcode/DerivedData/meeting_app-*/Build/Products/Debug/meeting_app.app
     ```
   - 或者使用 Finder：
     - 打开 Finder
     - 按 `Cmd + Shift + G` 打开"前往文件夹"
     - 输入：`~/Library/Developer/Xcode/DerivedData`
     - 找到 `meeting_app-*` 文件夹
     - 进入 `Build/Products/Debug/`
     - 找到 `meeting_app.app`

4. **启用权限**
   - 选择应用后，确保应用旁边的开关已打开

### 方法 3：使用终端命令（高级用户）

如果知道应用的完整路径，可以使用终端命令：

```bash
# 查找应用路径
find ~/Library/Developer/Xcode/DerivedData -name "meeting_app.app" -type d

# 使用 tccutil 重置权限（需要管理员权限）
sudo tccutil reset Microphone com.bigjoe.meetingApp

# 然后重新运行应用并加入会议
```

## 验证权限

### 检查应用是否在权限列表中

1. 打开"系统设置 > 隐私与安全性 > 麦克风"
2. 查找应用名称（通常是 `meeting_app` 或 `Runner`）
3. 确认应用旁边的开关已打开

### 检查应用 Bundle ID

应用的 Bundle ID 是：`com.bigjoe.meetingApp`

如果系统设置中显示的是不同的名称，可能是：
- 应用名称显示为 `Runner`（这是 Flutter 默认的应用名称）
- 或者显示为 `meeting_app`（这是 PRODUCT_NAME）

## 常见问题

### Q1: 为什么应用不在列表中？

**A:** 应用只有在首次请求麦克风权限时才会出现在列表中。如果应用还没有调用过 `getUserMedia`，它就不会出现在列表中。

### Q2: 如何确认应用已请求权限？

**A:** 查看应用的控制台输出，查找以下日志：
- `📤 [音频传输] 开始获取本地媒体流`
- 如果有权限错误，会显示：`❌ [音频传输] 权限被拒绝`

### Q3: 权限请求对话框没有弹出？

**A:** 可能的原因：
1. 应用还没有调用 `getUserMedia`（需要加入会议）
2. 权限已被拒绝，需要手动在系统设置中启用
3. 应用正在调试模式运行，某些情况下权限请求可能被抑制

### Q4: 如何重置权限？

**A:** 使用终端命令：
```bash
sudo tccutil reset Microphone com.bigjoe.meetingApp
```
然后重新运行应用。

## 调试步骤

1. **检查 Info.plist 配置**
   - 确认 `NSMicrophoneUsageDescription` 已正确设置
   - 文件位置：`frontend/macos/Runner/Info.plist`

2. **检查 Entitlements 配置**
   - 确认 `com.apple.security.device.microphone` 已设置为 `true`
   - 文件位置：`frontend/macos/Runner/DebugProfile.entitlements`

3. **重新编译应用**
   ```bash
   cd frontend
   flutter clean
   flutter pub get
   flutter run -d macos
   ```

4. **查看控制台日志**
   - 运行应用时查看控制台输出
   - 查找 `[音频传输]` 相关的日志
   - 如果有错误，会显示详细的错误信息

## 测试权限

加入会议后，检查以下内容：

1. **系统麦克风图标**
   - 在菜单栏中查看麦克风图标是否点亮
   - 如果点亮，说明应用正在使用麦克风

2. **应用内麦克风状态**
   - 在会议界面查看麦克风图标
   - 绿色表示麦克风已启用
   - 红色表示麦克风已静音

3. **控制台日志**
   - 查看是否有 `✅ [音频传输] 成功获取本地媒体流` 日志
   - 查看是否有 `📤 [音频传输] 音频轨道详情` 日志

## 联系支持

如果以上方法都无法解决问题，请提供以下信息：

1. macOS 版本
2. Flutter 版本（`flutter --version`）
3. 应用控制台日志（特别是包含 `[音频传输]` 的日志）
4. 系统设置中是否能看到应用
5. 应用的 Bundle ID（`com.bigjoe.meetingApp`）







