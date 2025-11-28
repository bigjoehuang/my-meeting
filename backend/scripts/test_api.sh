#!/bin/bash

# API 测试脚本
# 用于测试所有 API 接口，支持重复运行

set -e

# 配置
API_BASE_URL="${API_BASE_URL:-http://localhost:8080/api/v1}"
TEST_USERNAME="testuser_$(date +%s)"
TEST_EMAIL="test_$(date +%s)@example.com"
TEST_PASSWORD="testpass123"
TEST_NICKNAME="Test User"

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 计数器
PASSED=0
FAILED=0

# 辅助函数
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

# 检查服务器是否运行
check_server() {
    print_test "检查服务器连接"
    if curl -s -f "${API_BASE_URL%/api/v1}" > /dev/null 2>&1; then
        print_success "服务器连接正常"
    else
        print_error "无法连接到服务器，请确保服务器正在运行"
        exit 1
    fi
}

# 1. 用户注册
test_register() {
    print_test "用户注册"
    
    RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "${API_BASE_URL}/users/register" \
        -H "Content-Type: application/json" \
        -d "{
            \"username\": \"${TEST_USERNAME}\",
            \"email\": \"${TEST_EMAIL}\",
            \"password\": \"${TEST_PASSWORD}\",
            \"nickname\": \"${TEST_NICKNAME}\"
        }")
    
    HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
    BODY=$(echo "$RESPONSE" | sed '$d')
    
    if [ "$HTTP_CODE" -eq 201 ] || [ "$HTTP_CODE" -eq 200 ]; then
        USER_ID=$(echo "$BODY" | grep -o '"id":[0-9]*' | head -1 | cut -d':' -f2)
        print_success "用户注册成功 (User ID: ${USER_ID})"
        echo "$USER_ID" > /tmp/test_user_id.txt
        return 0
    else
        print_error "用户注册失败 (HTTP $HTTP_CODE): $BODY"
        return 1
    fi
}

# 2. 用户登录
test_login() {
    print_test "用户登录"
    
    RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "${API_BASE_URL}/users/login" \
        -H "Content-Type: application/json" \
        -d "{
            \"username\": \"${TEST_USERNAME}\",
            \"password\": \"${TEST_PASSWORD}\"
        }")
    
    HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
    BODY=$(echo "$RESPONSE" | sed '$d')
    
    if [ "$HTTP_CODE" -eq 200 ]; then
        TOKEN=$(echo "$BODY" | grep -o '"token":"[^"]*"' | cut -d'"' -f4)
        if [ -n "$TOKEN" ]; then
            print_success "登录成功，获取到 Token"
            echo "$TOKEN" > /tmp/test_token.txt
            return 0
        else
            print_error "登录成功但未获取到 Token"
            return 1
        fi
    else
        print_error "登录失败 (HTTP $HTTP_CODE): $BODY"
        return 1
    fi
}

# 3. 获取用户信息
test_get_user() {
    print_test "获取用户信息"
    
    TOKEN=$(cat /tmp/test_token.txt 2>/dev/null || echo "")
    USER_ID=$(cat /tmp/test_user_id.txt 2>/dev/null || echo "")
    
    if [ -z "$TOKEN" ] || [ -z "$USER_ID" ]; then
        print_error "缺少 Token 或 User ID，跳过测试"
        return 1
    fi
    
    RESPONSE=$(curl -s -w "\n%{http_code}" -X GET "${API_BASE_URL}/users/${USER_ID}" \
        -H "Authorization: Bearer ${TOKEN}")
    
    HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
    BODY=$(echo "$RESPONSE" | sed '$d')
    
    if [ "$HTTP_CODE" -eq 200 ]; then
        print_success "获取用户信息成功"
        return 0
    else
        print_error "获取用户信息失败 (HTTP $HTTP_CODE): $BODY"
        return 1
    fi
}

# 4. 创建会议
test_create_meeting() {
    print_test "创建会议"
    
    TOKEN=$(cat /tmp/test_token.txt 2>/dev/null || echo "")
    
    if [ -z "$TOKEN" ]; then
        print_error "缺少 Token，跳过测试"
        return 1
    fi
    
    RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "${API_BASE_URL}/meetings" \
        -H "Authorization: Bearer ${TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"title\": \"Test Meeting $(date +%s)\",
            \"description\": \"This is a test meeting\",
            \"max_participants\": 10
        }")
    
    HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
    BODY=$(echo "$RESPONSE" | sed '$d')
    
    if [ "$HTTP_CODE" -eq 201 ] || [ "$HTTP_CODE" -eq 200 ]; then
        MEETING_ID=$(echo "$BODY" | grep -o '"id":[0-9]*' | head -1 | cut -d':' -f2)
        print_success "创建会议成功 (Meeting ID: ${MEETING_ID})"
        echo "$MEETING_ID" > /tmp/test_meeting_id.txt
        return 0
    else
        print_error "创建会议失败 (HTTP $HTTP_CODE): $BODY"
        return 1
    fi
}

# 5. 获取会议详情
test_get_meeting() {
    print_test "获取会议详情"
    
    TOKEN=$(cat /tmp/test_token.txt 2>/dev/null || echo "")
    MEETING_ID=$(cat /tmp/test_meeting_id.txt 2>/dev/null || echo "")
    
    if [ -z "$TOKEN" ] || [ -z "$MEETING_ID" ]; then
        print_error "缺少 Token 或 Meeting ID，跳过测试"
        return 1
    fi
    
    RESPONSE=$(curl -s -w "\n%{http_code}" -X GET "${API_BASE_URL}/meetings/${MEETING_ID}" \
        -H "Authorization: Bearer ${TOKEN}")
    
    HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
    BODY=$(echo "$RESPONSE" | sed '$d')
    
    if [ "$HTTP_CODE" -eq 200 ]; then
        print_success "获取会议详情成功"
        return 0
    else
        print_error "获取会议详情失败 (HTTP $HTTP_CODE): $BODY"
        return 1
    fi
}

# 6. 创建邀请码
test_create_invitation() {
    print_test "创建邀请码"
    
    TOKEN=$(cat /tmp/test_token.txt 2>/dev/null || echo "")
    MEETING_ID=$(cat /tmp/test_meeting_id.txt 2>/dev/null || echo "")
    
    if [ -z "$TOKEN" ] || [ -z "$MEETING_ID" ]; then
        print_error "缺少 Token 或 Meeting ID，跳过测试"
        return 1
    fi
    
    RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "${API_BASE_URL}/meetings/${MEETING_ID}/invitations" \
        -H "Authorization: Bearer ${TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"expiration_hours\": 24,
            \"max_uses\": 10
        }")
    
    HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
    BODY=$(echo "$RESPONSE" | sed '$d')
    
    if [ "$HTTP_CODE" -eq 201 ] || [ "$HTTP_CODE" -eq 200 ]; then
        INVITE_CODE=$(echo "$BODY" | grep -o '"invite_code":"[^"]*"' | cut -d'"' -f4)
        print_success "创建邀请码成功 (Code: ${INVITE_CODE})"
        echo "$INVITE_CODE" > /tmp/test_invite_code.txt
        return 0
    else
        print_error "创建邀请码失败 (HTTP $HTTP_CODE): $BODY"
        return 1
    fi
}

# 7. 加入会议
test_join_meeting() {
    print_test "加入会议"
    
    TOKEN=$(cat /tmp/test_token.txt 2>/dev/null || echo "")
    MEETING_ID=$(cat /tmp/test_meeting_id.txt 2>/dev/null || echo "")
    INVITE_CODE=$(cat /tmp/test_invite_code.txt 2>/dev/null || echo "")
    
    if [ -z "$TOKEN" ] || [ -z "$MEETING_ID" ] || [ -z "$INVITE_CODE" ]; then
        print_error "缺少必要信息，跳过测试"
        return 1
    fi
    
    RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "${API_BASE_URL}/meetings/${MEETING_ID}/join" \
        -H "Authorization: Bearer ${TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"invite_code\": \"${INVITE_CODE}\"
        }")
    
    HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
    BODY=$(echo "$RESPONSE" | sed '$d')
    
    if [ "$HTTP_CODE" -eq 200 ]; then
        PARTICIPANT_ID=$(echo "$BODY" | grep -o '"participant_id":[0-9]*' | head -1 | cut -d':' -f2)
        print_success "加入会议成功 (Participant ID: ${PARTICIPANT_ID})"
        echo "$PARTICIPANT_ID" > /tmp/test_participant_id.txt
        return 0
    else
        print_error "加入会议失败 (HTTP $HTTP_CODE): $BODY"
        return 1
    fi
}

# 8. 获取参与者列表
test_get_participants() {
    print_test "获取参与者列表"
    
    TOKEN=$(cat /tmp/test_token.txt 2>/dev/null || echo "")
    MEETING_ID=$(cat /tmp/test_meeting_id.txt 2>/dev/null || echo "")
    
    if [ -z "$TOKEN" ] || [ -z "$MEETING_ID" ]; then
        print_error "缺少 Token 或 Meeting ID，跳过测试"
        return 1
    fi
    
    RESPONSE=$(curl -s -w "\n%{http_code}" -X GET "${API_BASE_URL}/meetings/${MEETING_ID}/participants" \
        -H "Authorization: Bearer ${TOKEN}")
    
    HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
    BODY=$(echo "$RESPONSE" | sed '$d')
    
    if [ "$HTTP_CODE" -eq 200 ]; then
        print_success "获取参与者列表成功"
        return 0
    else
        print_error "获取参与者列表失败 (HTTP $HTTP_CODE): $BODY"
        return 1
    fi
}

# 9. 发送消息
test_send_message() {
    print_test "发送消息"
    
    TOKEN=$(cat /tmp/test_token.txt 2>/dev/null || echo "")
    MEETING_ID=$(cat /tmp/test_meeting_id.txt 2>/dev/null || echo "")
    
    if [ -z "$TOKEN" ] || [ -z "$MEETING_ID" ]; then
        print_error "缺少 Token 或 Meeting ID，跳过测试"
        return 1
    fi
    
    RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "${API_BASE_URL}/meetings/${MEETING_ID}/messages" \
        -H "Authorization: Bearer ${TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{
            \"message_type\": \"text\",
            \"content\": \"Hello, this is a test message!\"
        }")
    
    HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
    BODY=$(echo "$RESPONSE" | sed '$d')
    
    if [ "$HTTP_CODE" -eq 201 ] || [ "$HTTP_CODE" -eq 200 ]; then
        MESSAGE_ID=$(echo "$BODY" | grep -o '"id":[0-9]*' | head -1 | cut -d':' -f2)
        print_success "发送消息成功 (Message ID: ${MESSAGE_ID})"
        echo "$MESSAGE_ID" > /tmp/test_message_id.txt
        return 0
    else
        print_error "发送消息失败 (HTTP $HTTP_CODE): $BODY"
        return 1
    fi
}

# 10. 获取消息列表
test_get_messages() {
    print_test "获取消息列表"
    
    TOKEN=$(cat /tmp/test_token.txt 2>/dev/null || echo "")
    MEETING_ID=$(cat /tmp/test_meeting_id.txt 2>/dev/null || echo "")
    
    if [ -z "$TOKEN" ] || [ -z "$MEETING_ID" ]; then
        print_error "缺少 Token 或 Meeting ID，跳过测试"
        return 1
    fi
    
    RESPONSE=$(curl -s -w "\n%{http_code}" -X GET "${API_BASE_URL}/meetings/${MEETING_ID}/messages?limit=10" \
        -H "Authorization: Bearer ${TOKEN}")
    
    HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
    BODY=$(echo "$RESPONSE" | sed '$d')
    
    if [ "$HTTP_CODE" -eq 200 ]; then
        print_success "获取消息列表成功"
        return 0
    else
        print_error "获取消息列表失败 (HTTP $HTTP_CODE): $BODY"
        return 1
    fi
}

# 11. 删除消息
test_delete_message() {
    print_test "删除消息"
    
    TOKEN=$(cat /tmp/test_token.txt 2>/dev/null || echo "")
    MEETING_ID=$(cat /tmp/test_meeting_id.txt 2>/dev/null || echo "")
    MESSAGE_ID=$(cat /tmp/test_message_id.txt 2>/dev/null || echo "")
    
    if [ -z "$TOKEN" ] || [ -z "$MEETING_ID" ] || [ -z "$MESSAGE_ID" ]; then
        print_error "缺少必要信息，跳过测试"
        return 1
    fi
    
    RESPONSE=$(curl -s -w "\n%{http_code}" -X DELETE "${API_BASE_URL}/meetings/${MEETING_ID}/messages/${MESSAGE_ID}" \
        -H "Authorization: Bearer ${TOKEN}")
    
    HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
    BODY=$(echo "$RESPONSE" | sed '$d')
    
    if [ "$HTTP_CODE" -eq 200 ]; then
        print_success "删除消息成功"
        return 0
    else
        print_error "删除消息失败 (HTTP $HTTP_CODE): $BODY"
        return 1
    fi
}

# 12. 获取录制列表
test_get_recordings() {
    print_test "获取录制列表"
    
    TOKEN=$(cat /tmp/test_token.txt 2>/dev/null || echo "")
    MEETING_ID=$(cat /tmp/test_meeting_id.txt 2>/dev/null || echo "")
    
    if [ -z "$TOKEN" ] || [ -z "$MEETING_ID" ]; then
        print_error "缺少 Token 或 Meeting ID，跳过测试"
        return 1
    fi
    
    RESPONSE=$(curl -s -w "\n%{http_code}" -X GET "${API_BASE_URL}/meetings/${MEETING_ID}/recordings" \
        -H "Authorization: Bearer ${TOKEN}")
    
    HTTP_CODE=$(echo "$RESPONSE" | tail -n1)
    BODY=$(echo "$RESPONSE" | sed '$d')
    
    if [ "$HTTP_CODE" -eq 200 ]; then
        print_success "获取录制列表成功"
        return 0
    else
        print_error "获取录制列表失败 (HTTP $HTTP_CODE): $BODY"
        return 1
    fi
}

# 清理测试数据
cleanup() {
    echo ""
    echo -e "${YELLOW}清理测试临时文件...${NC}"
    rm -f /tmp/test_*.txt
    print_success "清理完成"
}

# 主测试流程
main() {
    echo "=========================================="
    echo "  API 接口测试脚本"
    echo "=========================================="
    echo ""
    
    # 检查服务器
    check_server
    echo ""
    
    # 执行测试
    test_register
    test_login
    test_get_user
    test_create_meeting
    test_get_meeting
    test_create_invitation
    test_join_meeting
    test_get_participants
    test_send_message
    test_get_messages
    test_delete_message
    test_get_recordings
    
    # 输出结果
    echo ""
    echo "=========================================="
    echo "  测试结果汇总"
    echo "=========================================="
    echo -e "${GREEN}通过: ${PASSED}${NC}"
    echo -e "${RED}失败: ${FAILED}${NC}"
    echo "总计: $((PASSED + FAILED))"
    echo ""
    
    # 清理
    if [ "$FAILED" -eq 0 ]; then
        cleanup
        exit 0
    else
        echo -e "${YELLOW}注意: 部分测试失败，保留临时文件用于调试${NC}"
        exit 1
    fi
}

# 捕获退出信号，执行清理
trap cleanup EXIT

# 运行主函数
main

