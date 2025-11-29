#!/bin/bash

# 测试环境设置脚本
# 支持 conda 和 venv 两种方式

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "=========================================="
echo "  测试环境设置"
echo "=========================================="
echo ""

# 检查 conda 是否可用
if command -v conda &> /dev/null; then
    echo "检测到 conda，使用 conda 环境..."
    echo ""
    
    # 检查环境是否已存在
    if conda env list | grep -q "meeting-app-test"; then
        echo "环境 'meeting-app-test' 已存在"
        read -p "是否重新创建？(y/N): " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            echo "删除旧环境..."
            conda env remove -n meeting-app-test -y
        else
            echo "使用现有环境"
            echo ""
            echo "激活环境:"
            echo "  conda activate meeting-app-test"
            exit 0
        fi
    fi
    
    echo "创建 conda 环境..."
    conda env create -f environment.yml
    
    echo ""
    echo "✓ Conda 环境创建成功！"
    echo ""
    echo "使用方法:"
    echo "  1. 激活环境: conda activate meeting-app-test"
    echo "  2. 运行测试: python3 scripts/test_api_refactored.py"
    echo "  3. 退出环境: conda deactivate"
    
elif command -v python3 &> /dev/null; then
    echo "使用 Python venv..."
    echo ""
    
    if [ -d "venv" ]; then
        echo "虚拟环境 'venv' 已存在"
        read -p "是否重新创建？(y/N): " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            echo "删除旧环境..."
            rm -rf venv
        else
            echo "使用现有环境"
            echo ""
            echo "激活环境:"
            echo "  source venv/bin/activate  # Linux/macOS"
            echo "  venv\\Scripts\\activate     # Windows"
            exit 0
        fi
    fi
    
    echo "创建虚拟环境..."
    python3 -m venv venv
    
    echo "激活虚拟环境..."
    source venv/bin/activate
    
    echo "安装依赖..."
    pip install --upgrade pip
    pip install -r requirements-test.txt
    
    echo ""
    echo "✓ 虚拟环境创建成功！"
    echo ""
    echo "使用方法:"
    echo "  1. 激活环境: source venv/bin/activate"
    echo "  2. 运行测试: python3 scripts/test_api_refactored.py"
    echo "  3. 退出环境: deactivate"
    
else
    echo "错误: 未找到 conda 或 python3"
    echo ""
    echo "请安装以下之一:"
    echo "  - Conda: https://docs.conda.io/en/latest/miniconda.html"
    echo "  - Python 3: https://www.python.org/downloads/"
    exit 1
fi

echo ""
echo "=========================================="

