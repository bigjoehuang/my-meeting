# 测试框架使用指南

## 概述

为了避免测试脚本重复编写，我们创建了统一的测试工具库 `test_utils.py`，所有测试脚本都可以复用这些工具函数。

## 测试工具库 (`test_utils.py`)

### 核心组件

#### 1. `HTTPClient` - HTTP 客户端
提供统一的 HTTP 请求接口，避免重复的请求代码。

```python
from test_utils import HTTPClient

client = HTTPClient("http://localhost:8080/api/v1")
status, data = client.post("/users/register", data={...})
status, data = client.get("/users/1", headers={...})
```

#### 2. `TestUser` - 测试用户管理
自动管理测试用户的注册和登录。

```python
from test_utils import TestUser, HTTPClient

client = HTTPClient("http://localhost:8080/api/v1")
user = TestUser(client, "test_prefix")
user.setup()  # 自动注册和登录
token = user.token
headers = user.get_auth_header()
```

#### 3. `TestMeeting` - 测试会议管理
自动管理测试会议的创建。

```python
from test_utils import TestMeeting

meeting = TestMeeting(client, user)
meeting.create()  # 创建会议
meeting_id = meeting.meeting_id
```

#### 4. `TestCounter` - 测试计数器
统一管理测试通过/失败计数。

```python
from test_utils import TestCounter, print_success, print_error

counter = TestCounter()
print_success("测试通过", counter)
print_error("测试失败", counter)
print_summary(counter)  # 输出总结
```

#### 5. 工具函数
- `print_test()` - 打印测试信息
- `print_success()` - 打印成功信息
- `print_error()` - 打印错误信息
- `print_info()` - 打印信息
- `print_summary()` - 打印测试总结

## 环境管理

### 使用 Conda（推荐）

#### 1. 创建虚拟环境

```bash
cd backend
conda env create -f environment.yml
```

#### 2. 激活环境

```bash
conda activate meeting-app-test
```

#### 3. 运行测试

```bash
python3 scripts/test_api_refactored.py
python3 scripts/test_websocket_refactored.py
```

#### 4. 退出环境

```bash
conda deactivate
```

### 使用 pip + venv

#### 1. 创建虚拟环境

```bash
cd backend
python3 -m venv venv
source venv/bin/activate  # Linux/macOS
# 或
venv\Scripts\activate  # Windows
```

#### 2. 安装依赖

```bash
pip install -r requirements-test.txt
```

#### 3. 运行测试

```bash
python3 scripts/test_api_refactored.py
python3 scripts/test_websocket_refactored.py
```

#### 4. 退出环境

```bash
deactivate
```

## 测试脚本对比

### 重构前（重复代码）

```python
# test_api.py - 436 行
def make_request(...):  # 重复的 HTTP 请求代码
    ...

def test_register():  # 重复的用户注册代码
    ...

def test_login():  # 重复的登录代码
    ...
```

### 重构后（代码重用）

```python
# test_api_refactored.py - 约 200 行
from test_utils import HTTPClient, TestUser, TestMeeting

# 使用工具类，代码简洁
user = TestUser(http_client, "test")
user.setup()  # 一行代码完成注册+登录

meeting = TestMeeting(http_client, user)
meeting.create()  # 一行代码创建会议
```

## 代码重用优势

### 1. 减少代码重复
- **之前**：每个测试脚本都有重复的 HTTP 请求代码（~100 行）
- **现在**：使用 `HTTPClient` 类，只需几行代码

### 2. 统一接口
- 所有测试脚本使用相同的接口
- 修改一处，所有测试受益

### 3. 易于维护
- 测试逻辑集中在工具库
- 测试脚本专注于测试用例

### 4. 易于扩展
- 添加新的工具函数，所有测试脚本都可以使用
- 添加新的测试脚本，直接复用工具库

## 测试脚本列表

### 重构后的脚本（推荐使用）

- `test_api_refactored.py` - API 测试（使用工具库）
- `test_websocket_refactored.py` - WebSocket 测试（使用工具库）
- `test_audio_conversation.py` - **音频对话效果测试**（自动测试入会和音频状态同步）

### 原始脚本（保留作为参考）

- `test_api.py` - 原始 API 测试脚本
- `test_websocket_simple.py` - 原始 WebSocket 测试脚本
- `test_websocket.sh` - Bash 版本的 WebSocket 测试
- `test_join_meeting.py` - 测试加入会议
- `test_invited_user.py` - 测试受邀用户功能

## 音频对话效果测试

### `test_audio_conversation.py`

**功能说明：**
- 自动创建会议和邀请码
- 自动创建多个用户（默认3个）并加入会议
- 建立多个 WebSocket 连接
- 测试音频静音/取消静音状态同步
- 测试聊天消息发送和接收

**使用方法：**
```bash
cd backend
python3 scripts/test_audio_conversation.py
```

**测试流程：**
1. 创建主持人用户和会议
2. 创建邀请码
3. 创建多个测试用户并加入会议
4. 建立所有用户的 WebSocket 连接
5. 测试音频状态同步（静音/取消静音）
6. 测试聊天消息发送和接收
7. 验证消息同步效果

**前置要求：**
- 需要安装 `websocket-client` 库：`pip install websocket-client`
- 服务器需要运行在 `http://localhost:8080`

**输出示例：**
```
============================================================
自动测试：入会并使用音频对话效果
============================================================

Testing: 创建测试会议
✓ 主持人用户创建成功 (User ID: 123)
✓ 会议创建成功 (Meeting ID: 456)
✓ 邀请码创建成功: ABC123

Testing: 测试音频对话效果
ℹ 创建 3 个测试用户并加入会议...
ℹ 建立 WebSocket 连接...
ℹ 等待所有用户同步...
Testing: 测试音频静音/取消静音状态同步
ℹ 用户1 执行静音操作...
✓ 所有用户收到用户1的静音状态 (2/2)
...
```

## 使用示例

### 创建新的测试脚本

```python
#!/usr/bin/env python3
from test_utils import (
    HTTPClient, TestUser, TestCounter,
    print_test, print_success, print_error, print_summary
)

# 初始化
counter = TestCounter()
client = HTTPClient("http://localhost:8080/api/v1")

# 设置测试用户
user = TestUser(client, "my_test")
user.setup()

# 执行测试
print_test("我的测试")
# ... 测试逻辑 ...
print_success("测试通过", counter)

# 输出结果
print_summary(counter)
```

## Makefile 集成

```bash
# 使用 conda 环境运行测试
make test-api-conda
make test-websocket-conda

# 或直接运行（需要先激活环境）
make test-api
make test-websocket
```

## 最佳实践

1. **使用重构后的脚本**：`*_refactored.py`
2. **使用 conda 环境**：统一管理依赖
3. **复用工具库**：不要重复编写相同的功能
4. **扩展工具库**：添加新的通用功能到 `test_utils.py`

## 迁移指南

### 从旧脚本迁移到新脚本

1. **导入工具库**
   ```python
   from test_utils import HTTPClient, TestUser, ...
   ```

2. **替换 HTTP 请求**
   ```python
   # 旧代码
   response = requests.post(...)
   
   # 新代码
   status, data = http_client.post(...)
   ```

3. **使用工具类**
   ```python
   # 旧代码
   # 手动注册和登录
   
   # 新代码
   user = TestUser(client, "test")
   user.setup()
   ```

4. **使用计数器**
   ```python
   # 旧代码
   global passed, failed
   passed += 1
   
   # 新代码
   print_success("消息", counter)
   ```

## 总结

通过统一的测试工具库和 conda 环境管理：

✅ **代码重用**：减少 60%+ 的重复代码  
✅ **易于维护**：修改一处，所有测试受益  
✅ **环境隔离**：conda 环境管理依赖  
✅ **易于扩展**：添加新测试脚本只需几行代码

