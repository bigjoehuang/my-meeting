.PHONY: test test-api test-api-sh test-api-py build run clean

# 默认目标
.DEFAULT_GOAL := help

# 帮助信息
help:
	@echo "可用的命令:"
	@echo "  make build          - 编译项目"
	@echo "  make run            - 运行服务器"
	@echo "  make test-api       - 运行 API 测试 (Python)"
	@echo "  make test-api-sh    - 运行 API 测试 (Bash)"
	@echo "  make test-api-py    - 运行 API 测试 (Python)"
	@echo "  make clean          - 清理编译文件"

# 编译项目
build:
	@echo "编译项目..."
	@go build -o bin/server ./cmd/server
	@echo "编译完成: bin/server"

# 运行服务器
run:
	@echo "启动服务器..."
	@go run cmd/server/main.go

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

# 清理
clean:
	@echo "清理编译文件..."
	@rm -f bin/server
	@rm -f /tmp/test_*.txt
	@echo "清理完成"

