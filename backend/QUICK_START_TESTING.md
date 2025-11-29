# 测试快速开始指南

## 一键设置测试环境

### 使用自动设置脚本（推荐）

```bash
cd backend
./setup_test_env.sh
```

脚本会自动：
- 检测 conda 或 python3
- 创建虚拟环境
- 安装所有依赖
- 提供使用说明

## 手动设置

### 方式 1: Conda（推荐）

```bash
# 1. 创建环境
conda env create -f environment.yml

# 2. 激活环境
conda activate meeting-app-test

# 3. 运行测试
python3 scripts/test_api_refactored.py
python3 scripts/test_websocket_refactored.py
```

### 方式 2: Python venv

```bash
# 1. 创建虚拟环境
python3 -m venv venv
source venv/bin/activate  # Linux/macOS
# 或 venv\Scripts\activate  # Windows

# 2. 安装依赖
pip install -r requirements-test.txt

# 3. 运行测试
python3 scripts/test_api_refactored.py
python3 scripts/test_websocket_refactored.py
```

## 使用 Makefile

```bash
# 使用 conda 环境
make test-api-conda
make test-websocket-conda

# 或直接运行（需要先激活环境）
make test-api-refactored
make test-websocket-refactored
```

## 测试脚本对比

### 推荐使用（重构版）

- ✅ `test_api_refactored.py` - API 测试（使用工具库）
- ✅ `test_websocket_refactored.py` - WebSocket 测试（使用工具库）

**优势：**
- 代码简洁（减少 60%+ 代码）
- 使用统一的工具库
- 易于维护和扩展

### 原始版本（保留作为参考）

- `test_api.py` - 原始 API 测试
- `test_websocket_simple.py` - 原始 WebSocket 测试

## 核心工具库

所有测试脚本都使用 `test_utils.py` 工具库：

```python
from test_utils import HTTPClient, TestUser, TestMeeting, TestCounter

# HTTP 客户端
client = HTTPClient("http://localhost:8080/api/v1")

# 测试用户（自动注册+登录）
user = TestUser(client, "test")
user.setup()

# 测试会议（自动创建）
meeting = TestMeeting(client, user)
meeting.create()

# 测试计数
counter = TestCounter()
print_success("测试通过", counter)
```

## 创建新测试脚本

```python
#!/usr/bin/env python3
from test_utils import (
    HTTPClient, TestUser, TestCounter,
    print_test, print_success, print_summary
)

counter = TestCounter()
client = HTTPClient("http://localhost:8080/api/v1")

# 一行代码设置测试用户
user = TestUser(client, "my_test")
user.setup()

# 执行测试
print_test("我的测试")
# ... 测试逻辑 ...
print_success("测试通过", counter)

# 输出结果
print_summary(counter)
```

## 验证测试

```bash
# 1. 确保服务器运行
cd backend
go run cmd/server/main.go

# 2. 运行测试（另一个终端）
conda activate meeting-app-test
python3 scripts/test_api_refactored.py
python3 scripts/test_websocket_refactored.py
```

## 常见问题

### Q: 如何切换测试环境？
A: 使用 `conda activate meeting-app-test` 或 `source venv/bin/activate`

### Q: 如何添加新的测试？
A: 创建新脚本，导入 `test_utils.py`，复用工具类

### Q: 如何更新依赖？
A: 修改 `environment.yml` 或 `requirements-test.txt`，重新创建环境

### Q: 测试可以重复运行吗？
A: 可以！每次运行使用时间戳生成唯一用户名，不会冲突

## 文档

- `scripts/README_TESTING.md` - 详细测试框架文档
- `TEST_FRAMEWORK_SUMMARY.md` - 重构总结
- `scripts/test_utils.py` - 工具库源码（有详细注释）

