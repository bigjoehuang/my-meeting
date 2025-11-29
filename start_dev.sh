#!/bin/bash

# 快速启动开发环境脚本

echo "=========================================="
echo "  会议应用开发环境启动脚本"
echo "=========================================="
echo ""

# 检查后端是否已编译
if [ ! -f "backend/bin/server" ]; then
    echo "📦 编译后端服务器..."
    cd backend
    go build -o bin/server ./cmd/server
    if [ $? -ne 0 ]; then
        echo "❌ 后端编译失败"
        exit 1
    fi
    cd ..
    echo "✅ 后端编译成功"
fi

# 检查前端依赖
if [ ! -d "frontend/.dart_tool" ]; then
    echo "📦 安装前端依赖..."
    cd frontend
    flutter pub get
    if [ $? -ne 0 ]; then
        echo "❌ 前端依赖安装失败"
        exit 1
    fi
    cd ..
    echo "✅ 前端依赖安装成功"
fi

echo ""
echo "🚀 启动后端服务器..."
cd backend
./bin/server > /tmp/meeting_backend.log 2>&1 &
BACKEND_PID=$!
echo "后端服务器 PID: $BACKEND_PID"
echo "日志文件: /tmp/meeting_backend.log"
cd ..

# 等待后端启动
sleep 2

# 检查后端是否启动成功
if curl -s http://localhost:8080/api/v1/users/register > /dev/null 2>&1; then
    echo "✅ 后端服务器启动成功"
else
    echo "⚠️  后端服务器可能未完全启动，请检查日志"
fi

echo ""
echo "📱 启动 Flutter 应用..."
echo "提示: 请确保已配置正确的后端地址"
echo "配置文件: frontend/lib/config/api_config.dart"
echo ""

cd frontend
flutter run

# 清理：当 Flutter 应用退出时，停止后端服务器
echo ""
echo "🛑 停止后端服务器..."
kill $BACKEND_PID 2>/dev/null
echo "✅ 开发环境已关闭"

