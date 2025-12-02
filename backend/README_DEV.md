# 后端开发指南

## 热加载开发

### 安装 Air

Air 是一个 Go 应用的热加载工具，可以在代码修改后自动重新编译和重启服务器。

```bash
# 安装 air
go install github.com/air-verse/air@latest

# 验证安装
air -v
```

### 使用热加载

```bash
# 进入后端目录
cd backend

# 启动开发模式（热加载）
air

# 或使用 Makefile
make dev
```

### 工作原理

1. Air 监控项目中的 `.go` 文件变化
2. 检测到变化后，自动执行编译命令
3. 编译成功后，自动重启服务器
4. 如果编译失败，会在终端显示错误信息

### 配置文件

Air 配置文件：`backend/.air.toml`

主要配置项：
- `build.cmd`: 编译命令
- `build.bin`: 编译后的二进制文件路径
- `build.exclude_dir`: 排除监控的目录
- `build.include_ext`: 监控的文件扩展名

### 排除的文件和目录

默认排除：
- `tmp/` - 临时文件目录
- `bin/` - 编译输出目录
- `scripts/` - 脚本目录
- `docs/` - 文档目录
- `testdata/` - 测试数据目录
- `*_test.go` - 测试文件

### 常见问题

#### 1. Air 未安装
```bash
go install github.com/air-verse/air@latest
```

#### 2. 端口被占用
如果服务器已经在运行，先停止它：
```bash
# 查找占用 8080 端口的进程
lsof -i :8080

# 停止进程
kill -9 <PID>
```

#### 3. 编译错误
Air 会在终端显示编译错误，修复错误后会自动重新编译。

#### 4. 修改配置文件后不生效
重启 Air（Ctrl+C 然后重新运行 `air`）。

### 开发建议

1. **使用热加载模式**：开发时始终使用 `air` 或 `make dev`，提高开发效率
2. **查看日志**：Air 会显示编译和运行日志，注意查看错误信息
3. **测试文件**：测试文件（`*_test.go`）默认被排除，不会触发重新编译
4. **配置文件**：修改 `.air.toml` 后需要重启 Air

### 其他运行方式

#### 普通运行（无热加载）
```bash
go run cmd/server/main.go
# 或
make run
```

#### 编译后运行
```bash
make build
./bin/server
```

