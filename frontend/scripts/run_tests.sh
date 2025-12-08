#!/bin/bash

# Flutter 测试运行脚本
# 用于运行所有类型的测试

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 进入前端目录
cd "$(dirname "$0")/.." || exit

echo -e "${GREEN}开始运行 Flutter 测试...${NC}"

# 检查 Flutter 是否安装
if ! command -v flutter &> /dev/null; then
    echo -e "${RED}错误: Flutter 未安装或不在 PATH 中${NC}"
    exit 1
fi

# 获取参数
TEST_TYPE=${1:-all}

case $TEST_TYPE in
    unit)
        echo -e "${YELLOW}运行单元测试...${NC}"
        flutter test test/unit/
        ;;
    widget)
        echo -e "${YELLOW}运行 Widget 测试...${NC}"
        flutter test test/widget/
        ;;
    integration)
        echo -e "${YELLOW}运行集成测试...${NC}"
        flutter test test/integration/
        ;;
    all)
        echo -e "${YELLOW}运行所有测试...${NC}"
        flutter test
        ;;
    coverage)
        echo -e "${YELLOW}生成测试覆盖率报告...${NC}"
        flutter test --coverage
        if [ -f coverage/lcov.info ]; then
            echo -e "${GREEN}覆盖率报告已生成: coverage/lcov.info${NC}"
        fi
        ;;
    *)
        echo -e "${RED}未知的测试类型: $TEST_TYPE${NC}"
        echo "用法: $0 [unit|widget|integration|all|coverage]"
        exit 1
        ;;
esac

echo -e "${GREEN}测试完成!${NC}"


