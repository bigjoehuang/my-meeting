#!/usr/bin/env python3
"""
API 测试脚本
用于测试所有 API 接口，支持重复运行
使用标准库 urllib，无需额外依赖
"""

import json
import sys
import time
import urllib.request
import urllib.parse
import urllib.error
from typing import Optional, Dict, Any

# 配置
API_BASE_URL = "http://localhost:8080/api/v1"
TEST_USERNAME = f"testuser_{int(time.time())}"
TEST_EMAIL = f"test_{int(time.time())}@example.com"
TEST_PASSWORD = "testpass123"
TEST_NICKNAME = "Test User"

# 计数器
passed = 0
failed = 0
test_data = {}


class Colors:
    RED = '\033[0;31m'
    GREEN = '\033[0;32m'
    YELLOW = '\033[1;33m'
    NC = '\033[0m'  # No Color


def print_test(msg: str):
    print(f"{Colors.YELLOW}Testing: {msg}{Colors.NC}")


def print_success(msg: str):
    global passed
    print(f"{Colors.GREEN}✓ {msg}{Colors.NC}")
    passed += 1


def print_error(msg: str):
    global failed
    print(f"{Colors.RED}✗ {msg}{Colors.NC}")
    failed += 1


def make_request(method: str, url: str, headers: Optional[Dict[str, str]] = None, 
                 data: Optional[Dict[str, Any]] = None) -> tuple[int, Dict[str, Any]]:
    """发送HTTP请求"""
    try:
        req_data = None
        if data:
            req_data = json.dumps(data).encode('utf-8')
        
        req = urllib.request.Request(url, data=req_data, method=method)
        
        if headers:
            for key, value in headers.items():
                req.add_header(key, value)
        
        if data:
            req.add_header('Content-Type', 'application/json')
        
        with urllib.request.urlopen(req, timeout=10) as response:
            status_code = response.getcode()
            body = response.read().decode('utf-8')
            try:
                body_json = json.loads(body)
            except json.JSONDecodeError:
                body_json = {"raw": body}
            return status_code, body_json
    except urllib.error.HTTPError as e:
        body = e.read().decode('utf-8') if e.fp else ""
        try:
            body_json = json.loads(body)
        except json.JSONDecodeError:
            body_json = {"error": body, "raw": body}
        return e.code, body_json
    except Exception as e:
        return 0, {"error": str(e)}


def check_server() -> bool:
    """检查服务器是否运行"""
    print_test("检查服务器连接")
    try:
        status_code, _ = make_request("GET", API_BASE_URL.replace("/api/v1", ""))
        if status_code in [200, 404]:
            print_success("服务器连接正常")
            return True
    except Exception:
        pass
    
    print_error("无法连接到服务器，请确保服务器正在运行")
    return False


def test_register() -> bool:
    """测试用户注册"""
    print_test("用户注册")
    
    status_code, data = make_request(
        "POST",
        f"{API_BASE_URL}/users/register",
        data={
            "username": TEST_USERNAME,
            "email": TEST_EMAIL,
            "password": TEST_PASSWORD,
            "nickname": TEST_NICKNAME
        }
    )
    
    if status_code in [200, 201]:
        if "data" in data and "id" in data["data"]:
            user_id = data["data"]["id"]
            test_data["user_id"] = user_id
            print_success(f"用户注册成功 (User ID: {user_id})")
            return True
        else:
            print_error(f"用户注册响应格式错误: {data}")
            return False
    else:
        print_error(f"用户注册失败 (HTTP {status_code}): {data}")
        return False


def test_login() -> bool:
    """测试用户登录"""
    print_test("用户登录")
    
    status_code, data = make_request(
        "POST",
        f"{API_BASE_URL}/users/login",
        data={
            "username": TEST_USERNAME,
            "password": TEST_PASSWORD
        }
    )
    
    if status_code == 200:
        if "data" in data and "token" in data["data"]:
            token = data["data"]["token"]
            test_data["token"] = token
            print_success("登录成功，获取到 Token")
            return True
        else:
            print_error("登录成功但未获取到 Token")
            print_error(f"响应数据: {data}")
            return False
    else:
        print_error(f"登录失败 (HTTP {status_code}): {data}")
        return False


def test_get_user() -> bool:
    """测试获取用户信息"""
    print_test("获取用户信息")
    
    if "token" not in test_data or "user_id" not in test_data:
        print_error("缺少 Token 或 User ID，跳过测试")
        return False
    
    status_code, data = make_request(
        "GET",
        f"{API_BASE_URL}/users/{test_data['user_id']}",
        headers={"Authorization": f"Bearer {test_data['token']}"}
    )
    
    if status_code == 200:
        print_success("获取用户信息成功")
        return True
    else:
        print_error(f"获取用户信息失败 (HTTP {status_code}): {data}")
        return False


def test_create_meeting() -> bool:
    """测试创建会议"""
    print_test("创建会议")
    
    if "token" not in test_data:
        print_error("缺少 Token，跳过测试")
        return False
    
    status_code, data = make_request(
        "POST",
        f"{API_BASE_URL}/meetings",
        headers={"Authorization": f"Bearer {test_data['token']}"},
        data={
            "title": f"Test Meeting {int(time.time())}",
            "description": "This is a test meeting",
            "max_participants": 10
        }
    )
    
    if status_code in [200, 201]:
        if "data" in data and "id" in data["data"]:
            meeting_id = data["data"]["id"]
            test_data["meeting_id"] = meeting_id
            print_success(f"创建会议成功 (Meeting ID: {meeting_id})")
            return True
        else:
            print_error(f"创建会议响应格式错误: {data}")
            return False
    else:
        print_error(f"创建会议失败 (HTTP {status_code}): {data}")
        return False


def test_get_meeting() -> bool:
    """测试获取会议详情"""
    print_test("获取会议详情")
    
    if "token" not in test_data or "meeting_id" not in test_data:
        print_error("缺少 Token 或 Meeting ID，跳过测试")
        return False
    
    status_code, data = make_request(
        "GET",
        f"{API_BASE_URL}/meetings/{test_data['meeting_id']}",
        headers={"Authorization": f"Bearer {test_data['token']}"}
    )
    
    if status_code == 200:
        print_success("获取会议详情成功")
        return True
    else:
        print_error(f"获取会议详情失败 (HTTP {status_code}): {data}")
        return False


def test_create_invitation() -> bool:
    """测试创建邀请码"""
    print_test("创建邀请码")
    
    if "token" not in test_data or "meeting_id" not in test_data:
        print_error("缺少 Token 或 Meeting ID，跳过测试")
        return False
    
    status_code, data = make_request(
        "POST",
        f"{API_BASE_URL}/meetings/{test_data['meeting_id']}/invitations",
        headers={"Authorization": f"Bearer {test_data['token']}"},
        data={
            "expiration_hours": 24,
            "max_uses": 10
        }
    )
    
    if status_code in [200, 201]:
        if "data" in data and "invite_code" in data["data"]:
            invite_code = data["data"]["invite_code"]
            test_data["invite_code"] = invite_code
            print_success(f"创建邀请码成功 (Code: {invite_code})")
            return True
        else:
            print_error(f"创建邀请码响应格式错误: {data}")
            return False
    else:
        print_error(f"创建邀请码失败 (HTTP {status_code}): {data}")
        return False


def test_join_meeting() -> bool:
    """测试加入会议"""
    print_test("加入会议")
    
    if "token" not in test_data or "meeting_id" not in test_data or "invite_code" not in test_data:
        print_error("缺少必要信息，跳过测试")
        return False
    
    status_code, data = make_request(
        "POST",
        f"{API_BASE_URL}/meetings/{test_data['meeting_id']}/join",
        headers={"Authorization": f"Bearer {test_data['token']}"},
        data={
            "invite_code": test_data["invite_code"]
        }
    )
    
    if status_code == 200:
        if "data" in data and "participant_id" in data["data"]:
            participant_id = data["data"]["participant_id"]
            test_data["participant_id"] = participant_id
            print_success(f"加入会议成功 (Participant ID: {participant_id})")
            return True
        else:
            print_error(f"加入会议响应格式错误: {data}")
            return False
    else:
        print_error(f"加入会议失败 (HTTP {status_code}): {data}")
        return False


def test_get_participants() -> bool:
    """测试获取参与者列表"""
    print_test("获取参与者列表")
    
    if "token" not in test_data or "meeting_id" not in test_data:
        print_error("缺少 Token 或 Meeting ID，跳过测试")
        return False
    
    status_code, data = make_request(
        "GET",
        f"{API_BASE_URL}/meetings/{test_data['meeting_id']}/participants",
        headers={"Authorization": f"Bearer {test_data['token']}"}
    )
    
    if status_code == 200:
        print_success("获取参与者列表成功")
        return True
    else:
        print_error(f"获取参与者列表失败 (HTTP {status_code}): {data}")
        return False


def test_send_message() -> bool:
    """测试发送消息"""
    print_test("发送消息")
    
    if "token" not in test_data or "meeting_id" not in test_data:
        print_error("缺少 Token 或 Meeting ID，跳过测试")
        return False
    
    status_code, data = make_request(
        "POST",
        f"{API_BASE_URL}/meetings/{test_data['meeting_id']}/messages",
        headers={"Authorization": f"Bearer {test_data['token']}"},
        data={
            "message_type": "text",
            "content": "Hello, this is a test message!"
        }
    )
    
    if status_code in [200, 201]:
        if "data" in data and "id" in data["data"]:
            message_id = data["data"]["id"]
            test_data["message_id"] = message_id
            print_success(f"发送消息成功 (Message ID: {message_id})")
            return True
        else:
            print_error(f"发送消息响应格式错误: {data}")
            return False
    else:
        print_error(f"发送消息失败 (HTTP {status_code}): {data}")
        return False


def test_get_messages() -> bool:
    """测试获取消息列表"""
    print_test("获取消息列表")
    
    if "token" not in test_data or "meeting_id" not in test_data:
        print_error("缺少 Token 或 Meeting ID，跳过测试")
        return False
    
    status_code, data = make_request(
        "GET",
        f"{API_BASE_URL}/meetings/{test_data['meeting_id']}/messages?limit=10",
        headers={"Authorization": f"Bearer {test_data['token']}"}
    )
    
    if status_code == 200:
        print_success("获取消息列表成功")
        return True
    else:
        print_error(f"获取消息列表失败 (HTTP {status_code}): {data}")
        return False


def test_delete_message() -> bool:
    """测试删除消息"""
    print_test("删除消息")
    
    if "token" not in test_data or "meeting_id" not in test_data or "message_id" not in test_data:
        print_error("缺少必要信息，跳过测试")
        return False
    
    status_code, data = make_request(
        "DELETE",
        f"{API_BASE_URL}/meetings/{test_data['meeting_id']}/messages/{test_data['message_id']}",
        headers={"Authorization": f"Bearer {test_data['token']}"}
    )
    
    if status_code == 200:
        print_success("删除消息成功")
        return True
    else:
        print_error(f"删除消息失败 (HTTP {status_code}): {data}")
        return False


def test_get_recordings() -> bool:
    """测试获取录制列表"""
    print_test("获取录制列表")
    
    if "token" not in test_data or "meeting_id" not in test_data:
        print_error("缺少 Token 或 Meeting ID，跳过测试")
        return False
    
    status_code, data = make_request(
        "GET",
        f"{API_BASE_URL}/meetings/{test_data['meeting_id']}/recordings",
        headers={"Authorization": f"Bearer {test_data['token']}"}
    )
    
    if status_code == 200:
        print_success("获取录制列表成功")
        return True
    else:
        print_error(f"获取录制列表失败 (HTTP {status_code}): {data}")
        return False


def main():
    """主测试流程"""
    print("=" * 50)
    print("  API 接口测试脚本 (Python)")
    print("=" * 50)
    print()
    
    # 检查服务器
    if not check_server():
        sys.exit(1)
    print()
    
    # 执行测试
    test_register()
    test_login()
    test_get_user()
    test_create_meeting()
    test_get_meeting()
    test_create_invitation()
    test_join_meeting()
    test_get_participants()
    test_send_message()
    test_get_messages()
    test_delete_message()
    test_get_recordings()
    
    # 输出结果
    print()
    print("=" * 50)
    print("  测试结果汇总")
    print("=" * 50)
    print(f"{Colors.GREEN}通过: {passed}{Colors.NC}")
    print(f"{Colors.RED}失败: {failed}{Colors.NC}")
    print(f"总计: {passed + failed}")
    print()
    
    if failed == 0:
        print(f"{Colors.GREEN}所有测试通过！{Colors.NC}")
        sys.exit(0)
    else:
        print(f"{Colors.RED}部分测试失败！{Colors.NC}")
        sys.exit(1)


if __name__ == "__main__":
    main()
