.PHONY: test test-api test-api-sh test-api-py build run clean

# 默认目标
.DEFAULT_GOAL := help

# 帮助信息
help:
	@echo "可用的命令:"
	@echo "  make build              - 编译项目"
	@echo "  make run                - 运行服务器"
	@echo "  make dev                - 开发模式（热加载）"
	@echo "  make test-api           - 运行 API 测试 (Python)"
	@echo "  make test-api-sh        - 运行 API 测试 (Bash)"
	@echo "  make test-api-py        - 运行 API 测试 (Python)"
	@echo "  make test-websocket     - 运行 WebSocket 测试"
	@echo "  make clean              - 清理编译文件"

# 编译项目
build:
	@echo "编译项目..."
	@go build -o bin/server ./cmd/server
	@echo "编译完成: bin/server"

# 运行服务器
run:
	@echo "启动服务器..."
	@go run cmd/server/main.go

# 开发模式（热加载）
dev:
	@echo "启动开发模式（热加载）..."
	@if ! command -v air > /dev/null 2>&1; then \
		echo "❌ air 未安装，正在安装..."; \
		go install github.com/air-verse/air@latest; \
	fi
	@air

# 运行 API 测试 (默认使用 Python)
test-api: test-api-py

# 运行 API 测试 (Bash)
test-api-sh:
	@echo "运行 API 测试 (Bash)..."
	@bash scripts/test_api.sh

# 运行 API 测试 (Python)
test-api-py:
	@echo "运行 API 测试 (Python)..."
	@python3 scripts/test_api.py

# 运行 WebSocket 测试
test-websocket:
	@echo "运行 WebSocket 测试..."
	@python3 scripts/test_websocket_simple.py

# 运行重构后的测试（使用工具库）
test-api-refactored:
	@echo "运行 API 测试（重构版）..."
	@python3 scripts/test_api_refactored.py

test-websocket-refactored:
	@echo "运行 WebSocket 测试（重构版）..."
	@python3 scripts/test_websocket_refactored.py

# 使用 conda 环境运行测试
test-api-conda:
	@echo "运行 API 测试（conda 环境）..."
	@conda run -n meeting-app-test python3 scripts/test_api_refactored.py

test-websocket-conda:
	@echo "运行 WebSocket 测试（conda 环境）..."
	@conda run -n meeting-app-test python3 scripts/test_websocket_refactored.py

# 清理
clean:
	@echo "清理编译文件..."
	@rm -f bin/server
	@rm -f /tmp/test_*.txt
	@echo "清理完成"

