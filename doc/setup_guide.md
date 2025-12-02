# 项目开发环境搭建指南

## 1. 概述

本文档详细介绍了如何搭建会议软件项目的开发环境，包括后端服务、前端应用、数据库和其他依赖组件的安装与配置。

## 2. 系统要求

### 2.1 操作系统
- macOS 10.15+ / Windows 10+ / Linux (Ubuntu 20.04+/CentOS 7+)

### 2.2 硬件要求
- CPU: 4核以上
- 内存: 8GB以上
- 硬盘: 50GB以上可用空间

## 3. 后端开发环境搭建

### 3.1 安装Go语言环境

1. 访问[Go官网](https://golang.org/dl/)下载适合您操作系统的安装包
2. 安装Go（版本要求1.19+）
3. 验证安装：
```bash
go version
```

### 3.2 配置Go环境变量

在 ~/.bashrc 或 ~/.zshrc 中添加：
```bash
export GOPATH=$HOME/go
export PATH=$PATH:$GOPATH/bin
```

### 3.3 安装项目依赖

```bash
# 进入后端项目目录
cd backend

# 初始化Go模块
go mod init meeting-app

# 安装依赖包
go mod tidy
```

### 3.4 安装必要的Go工具

```bash
# 安装Gin框架
go get -u github.com/gin-gonic/gin

# 安装WebSocket库
go get -u github.com/gorilla/websocket

# 安装Pion WebRTC
go get -u github.com/pion/webrtc/v3

# 安装数据库驱动
go get -u github.com/lib/pq

# 安装Redis客户端
go get -u github.com/go-redis/redis/v8

# 安装配置管理工具
go get -u github.com/spf13/viper
```

## 4. 前端开发环境搭建

### 4.1 安装Flutter SDK

1. 访问[Flutter官网](https://flutter.dev/docs/get-started/install)下载适合您操作系统的安装包
2. 解压并配置环境变量：
```bash
export PATH="$PATH:`pwd`/flutter/bin"
```
3. 验证安装：
```bash
flutter doctor
```

### 4.2 配置开发环境

1. 安装Android Studio或VS Code
2. 安装Flutter和Dart插件
3. 配置Android SDK（如果需要Android开发）
4. 配置iOS开发环境（macOS only）

### 4.3 安装Flutter依赖

```bash
# 进入前端项目目录
cd frontend

# 获取依赖包
flutter pub get

# 安装flutter-webrtc插件
flutter pub add flutter_webrtc
```

## 5. 数据库环境搭建

### 5.1 安装PostgreSQL

#### macOS (使用Homebrew)
```bash
brew install postgresql
brew services start postgresql
```

#### Ubuntu
```bash
sudo apt update
sudo apt install postgresql postgresql-contrib
sudo systemctl start postgresql.service
```

#### Windows
从[PostgreSQL官网](https://www.postgresql.org/download/windows/)下载安装包并安装。

### 5.2 配置PostgreSQL

1. 创建数据库用户：
```bash
sudo -u postgres createuser --interactive --pwprompt
# 输入用户名： meeting_user
# 输入密码：meeting_pass
# 是否超级用户：n
# 是否允许创建数据库：y
# 是否允许创建角色：n
```

2. 创建数据库：
```bash
sudo -u postgres createdb meeting_app -O meeting_user
```

3. 连接数据库并创建表：
```bash
psql -U meeting_user -d meeting_app -h localhost
# 执行数据库初始化脚本
```

### 5.3 安装Redis

#### macOS
```bash
brew install redis
brew services start redis
```

#### Ubuntu
```bash
sudo apt update
sudo apt install redis-server
sudo systemctl start redis-server
```

## 6. Docker环境搭建（可选）

### 6.1 安装Docker

#### macOS
从[Docker官网](https://docs.docker.com/docker-for-mac/install/)下载Docker Desktop并安装。

#### Ubuntu
```bash
sudo apt update
sudo apt install docker.io docker-compose
sudo systemctl start docker
sudo systemctl enable docker
```

### 6.2 使用Docker运行依赖服务

创建 docker-compose.yml 文件：
```yaml
version: '3.8'

services:
  postgres:
    image: postgres:14
    container_name: meeting_postgres
    environment:
      POSTGRES_DB: meeting_app
      POSTGRES_USER: meeting_user
      POSTGRES_PASSWORD: meeting_pass
    ports:
      - "5432:5432"
    volumes:
      - postgres_data:/var/lib/postgresql/data

  redis:
    image: redis:7
    container_name: meeting_redis
    ports:
      - "6379:6379"
    volumes:
      - redis_data:/data

  minio:
    image: minio/minio:latest
    container_name: meeting_minio
    environment:
      MINIO_ROOT_USER: minioadmin
      MINIO_ROOT_PASSWORD: minioadmin
    ports:
      - "9000:9000"
      - "9001:9001"
    volumes:
      - minio_data:/data
    command: server /data --console-address ":9001"

volumes:
  postgres_data:
  redis_data:
  minio_data:
```

启动服务：
```bash
docker-compose up -d
```

## 7. 配置文件设置

### 7.1 后端配置文件

创建 config/config.yaml：
```yaml
server:
  port: 8080
  mode: debug # debug, release

database:
  host: localhost
  port: 5432
  user: meeting_user
  password: meeting_pass
  dbname: meeting_app
  sslmode: disable

redis:
  addr: localhost:6379
  password: ""
  db: 0

jwt:
  secret: meeting_app_secret_key
  expire: 86400 # 24小时

webrtc:
  stun_servers:
    - stun:stun.l.google.com:19302
  turn_servers: []
```

### 7.2 前端配置文件

创建 lib/config/constants.dart：
```dart
class AppConfig {
  static const String apiUrl = 'http://localhost:8080/api/v1';
  static const String signalingUrl = 'ws://localhost:8080/signaling/ws';
  static const String turnServer = '';
}
```

## 8. 项目初始化

### 8.1 后端项目初始化

1. 创建项目目录结构：
```
backend/
├── cmd/
│   └── server/
│       └── main.go
├── internal/
│   ├── app/
│   ├── handler/
│   ├── model/
│   ├── repository/
│   └── service/
├── config/
├── pkg/
├── docs/
└── go.mod
```

2. 初始化数据库表：
```bash
# 运行数据库迁移脚本
go run cmd/migrate/main.go
```

### 8.2 前端项目初始化

1. 创建项目目录结构：
```
frontend/
├── lib/
│   ├── config/
│   ├── models/
│   ├── screens/
│   ├── services/
│   ├── utils/
│   └── widgets/
├── assets/
├── test/
└── pubspec.yaml
```

## 9. 启动开发服务

### 9.1 启动后端服务

#### 方式一：普通运行（需要手动重启）
```bash
# 进入后端项目目录
cd backend

# 启动服务
go run cmd/server/main.go
# 或使用 Makefile
make run
```

#### 方式二：开发模式（热加载，推荐）
使用 `air` 工具实现代码热加载，修改代码后自动重新编译和重启：

```bash
# 进入后端项目目录
cd backend

# 安装 air（如果未安装）
go install github.com/air-verse/air@latest

# 启动开发模式（热加载）
air
# 或使用 Makefile
make dev
```

**热加载功能说明：**
- 修改 `.go` 文件后，`air` 会自动检测变化
- 自动重新编译项目
- 自动重启服务器
- 无需手动停止和重启

**配置文件：**
- Air 配置文件位于 `backend/.air.toml`
- 可以自定义监控的文件类型、排除目录等

### 9.2 启动前端应用

```bash
# 进入前端项目目录
cd frontend

# 启动开发服务器
flutter run
```

## 10. 开发工具推荐

### 10.1 后端开发工具
- **IDE**: GoLand, VS Code with Go插件
- **数据库工具**: pgAdmin, DBeaver
- **API测试工具**: Postman, Insomnia
- **调试工具**: Delve (Go调试器)

### 10.2 前端开发工具
- **IDE**: Android Studio, VS Code with Flutter插件
- **调试工具**: Flutter DevTools
- **设计工具**: Figma, Sketch

## 11. 常见问题及解决方案

### 11.1 Go模块问题
如果遇到模块依赖问题：
```bash
go clean -modcache
go mod tidy
```

### 11.2 Flutter环境问题
如果Flutter doctor显示错误：
```bash
flutter doctor --android-licenses
```

### 11.3 数据库连接问题
检查数据库服务是否启动：
```bash
# PostgreSQL
pg_isready -h localhost -p 5432

# Redis
redis-cli ping
```

### 11.4 权限问题
在Linux/macOS上，确保相关服务有正确的文件权限：
```bash
sudo chown -R $USER:$USER /path/to/project
```

## 12. 代码质量保证

### 12.1 后端代码检查
```bash
# 安装golangci-lint
go install github.com/golangci/golangci-lint/cmd/golangci-lint@latest

# 运行代码检查
golangci-lint run
```

### 12.2 前端代码检查
```bash
# 运行Flutter分析
flutter analyze

# 运行测试
flutter test
```

## 13. 版本控制

### 13.1 Git配置
```bash
git config --global user.name "Your Name"
git config --global user.email "your.email@example.com"
```

### 13.2 项目分支策略
- `main`: 生产环境代码
- `develop`: 开发环境代码
- `feature/*`: 功能开发分支
- `hotfix/*`: 紧急修复分支
- `release/*`: 发布准备分支

## 14. CI/CD配置（可选）

### 14.1 GitHub Actions配置
创建 .github/workflows/ci.yml：
```yaml
name: CI

on:
  push:
    branches: [ main, develop ]
  pull_request:
    branches: [ main, develop ]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
    - uses: actions/checkout@v3
    - name: Set up Go
      uses: actions/setup-go@v3
      with:
        go-version: 1.19
    - name: Test
      run: cd backend && go test -v ./...
```

通过以上步骤，您应该能够成功搭建会议软件项目的完整开发环境。如有任何问题，请参考各组件的官方文档或寻求团队支持。