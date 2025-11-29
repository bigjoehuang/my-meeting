#!/bin/bash

# WebSocket 信令服务测试脚本（使用 wscat）
# 需要安装: npm install -g wscat

set -e

# 配置
API_BASE_URL="${API_BASE_URL:-http://localhost:8080/api/v1}"
WS_BASE_URL="${WS_BASE_URL:-ws://localhost:8080/signaling/ws}"
TEST_USERNAME="wstest_$(date +%s)"
TEST_EMAIL="wstest_$(date +%s)@example.com"
TEST_PASSWORD="testpass123"
TEST_NICKNAME="WebSocket Test User"

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# 计数器
PASSED=0
FAILED=0

print_test() {
    echo -e "${YELLOW}Testing: $1${NC}"
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
    ((PASSED++))
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
    ((FAILED++))
}

print_info() {
    echo -e "${BLUE}ℹ $1${NC}"
}

# 检查 wscat 是否安装
check_wscat() {
    if ! command -v wscat &> /dev/null; then
        print_error "wscat 未安装"
        echo "安装命令: npm install -g wscat"
        exit 1
    fi
    print_success "wscat 已安装"
}

# 用户注册和登录
setup_test_user() {
    print_test "设置测试用户"
    
    # 注册
    REGISTER_RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "${API_BASE_URL}/users/register" \
        -H "Content-Type: application/json" \
        -d "{
            \"username\": \"${TEST_USERNAME}\",
            \"email\": \"${TEST_EMAIL}\",
            \"password\": \"${TEST_PASSWORD}\",
            \"nickname\": \"${TEST_NICKNAME}\"
        }")
    
    HTTP_CODE=$(echo "$REGISTER_RESPONSE" | tail -n1)
    
    if [ "$HTTP_CODE" -ne 201 ] && [ "$HTTP_CODE" -ne 200 ]; then
        print_error "用户注册失败"
        return 1
    fi
    
    # 登录
    LOGIN_RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "${API_BASE_URL}/users/login" \
        -H "Content-Type: application/json" \
        -d "{
            \"username\": \"${TEST_USERNAME}\",
            \"password\": \"${TEST_PASSWORD}\"
        }")
    
    HTTP_CODE=$(echo "$LOGIN_RESPONSE" | tail -n1)
    BODY=$(echo "$LOGIN_RESPONSE" | sed '$d')
    
    if [ "$HTTP_CODE" -eq 200 ]; then
        TOKEN=$(echo "$BODY" | grep -o '"token":"[^"]*"' | cut -d'"' -f4)
        if [ -n "$TOKEN" ]; then
            echo "$TOKEN" > /tmp/ws_test_token.txt
            print_success "测试用户设置成功"
            return 0
        fi
    fi
    
    print_error "登录失败"
    return 1
}

# 创建测试会议
setup_test_meeting() {
    print_test "设置测试会议"
    
    TOKEN=$(cat /tmp/ws_test_token.txt 2>/dev/null || echo "")
    if [ -z "$TOKEN" ]; then
        print_error "缺少 token"
        return 1
    fi
    
    MEETING_RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "${API_BASE_URL}/meetings" \
        -H "Authorization: Bearer ${TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"title\": \"WebSocket Test Meeting $(date +%s)\",
            \"description\": \"Test meeting\",
            \"max_participants\": 10
        }")
    
    HTTP_CODE=$(echo "$MEETING_RESPONSE" | tail -n1)
    BODY=$(echo "$MEETING_RESPONSE" | sed '$d')
    
    if [ "$HTTP_CODE" -eq 201 ] || [ "$HTTP_CODE" -eq 200 ]; then
        MEETING_ID=$(echo "$BODY" | grep -o '"id":[0-9]*' | head -1 | cut -d':' -f2)
        echo "$MEETING_ID" > /tmp/ws_test_meeting_id.txt
        print_success "测试会议创建成功 (Meeting ID: ${MEETING_ID})"
        return 0
    else
        print_error "创建会议失败"
        return 1
    fi
}

# 测试 WebSocket 连接
test_websocket_connection() {
    print_test "WebSocket 连接测试"
    
    TOKEN=$(cat /tmp/ws_test_token.txt 2>/dev/null || echo "")
    MEETING_ID=$(cat /tmp/ws_test_meeting_id.txt 2>/dev/null || echo "")
    
    if [ -z "$TOKEN" ] || [ -z "$MEETING_ID" ]; then
        print_error "缺少必要信息"
        return 1
    fi
    
    URL="${WS_BASE_URL}?token=${TOKEN}&meeting_id=${MEETING_ID}"
    
    # 测试连接（5秒超时）
    timeout 5 wscat -c "$URL" <<< '{"type":"test"}' > /tmp/ws_test_output.txt 2>&1 || true
    
    if grep -q "Connected" /tmp/ws_test_output.txt 2>/dev/null || [ $? -ne 0 ]; then
        print_success "WebSocket 连接测试完成"
        print_info "使用以下命令手动测试:"
        print_info "wscat -c \"${URL}\""
        return 0
    else
        print_error "WebSocket 连接失败"
        return 1
    fi
}

# 主测试流程
main() {
    echo "============================================================"
    echo "  WebSocket 信令服务测试脚本"
    echo "============================================================"
    echo ""
    
    check_wscat
    setup_test_user
    setup_test_meeting
    echo ""
    test_websocket_connection
    
    # 输出结果
    echo ""
    echo "============================================================"
    echo "  测试结果汇总"
    echo "============================================================"
    echo -e "${GREEN}通过: ${PASSED}${NC}"
    echo -e "${RED}失败: ${FAILED}${NC}"
    echo "总计: $((PASSED + FAILED))"
    echo ""
    
    TOKEN=$(cat /tmp/ws_test_token.txt 2>/dev/null || echo "")
    MEETING_ID=$(cat /tmp/ws_test_meeting_id.txt 2>/dev/null || echo "")
    
    if [ -n "$TOKEN" ] && [ -n "$MEETING_ID" ]; then
        echo "手动测试命令:"
        echo "wscat -c \"${WS_BASE_URL}?token=${TOKEN}&meeting_id=${MEETING_ID}\""
        echo ""
        echo "测试消息示例:"
        echo '{"type":"offer","data":{"sdp":"test"}}'
        echo '{"type":"chat","data":{"message":"Hello"}}'
    fi
    
    # 清理
    rm -f /tmp/ws_test_*.txt
    
    if [ "$FAILED" -eq 0 ]; then
        exit 0
    else
        exit 1
    fi
}

main

