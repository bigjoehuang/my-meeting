#!/usr/bin/env python3
"""
API 测试脚本（重构版）
使用统一的测试工具库，避免代码重复
"""

import sys
from test_utils import (
    HTTPClient, TestUser, TestMeeting, TestCounter,
    print_test, print_success, print_error, print_summary
)

# 配置
API_BASE_URL = "http://localhost:8080/api/v1"

# 初始化
counter = TestCounter()
http_client = HTTPClient(API_BASE_URL)
test_data = {}


def test_user_operations():
    """测试用户相关操作"""
    print_test("用户注册")
    test_user = TestUser(http_client, "api_test")
    
    if test_user.setup():
        test_data["user"] = test_user
        print_success(f"用户设置成功 (User ID: {test_user.user_id})", counter)
    else:
        print_error("用户设置失败", counter)
        return False
    
    print_test("获取用户信息")
    status_code, data = http_client.get(
        f"/users/{test_user.user_id}",
        headers=test_user.get_auth_header()
    )
    
    if status_code == 200:
        print_success("获取用户信息成功", counter)
    else:
        print_error(f"获取用户信息失败 (HTTP {status_code})", counter)
    
    return True


def test_meeting_operations():
    """测试会议相关操作"""
    if "user" not in test_data:
        print_error("缺少测试用户", counter)
        return False
    
    test_user = test_data["user"]
    
    print_test("创建会议")
    test_meeting = TestMeeting(http_client, test_user)
    
    if test_meeting.create():
        test_data["meeting"] = test_meeting
        print_success(f"创建会议成功 (Meeting ID: {test_meeting.meeting_id})", counter)
    else:
        print_error("创建会议失败", counter)
        return False
    
    print_test("获取会议详情")
    status_code, data = http_client.get(
        f"/meetings/{test_meeting.meeting_id}",
        headers=test_user.get_auth_header()
    )
    
    if status_code == 200:
        print_success("获取会议详情成功", counter)
    else:
        print_error(f"获取会议详情失败 (HTTP {status_code})", counter)
    
    return True


def test_invitation_operations():
    """测试邀请码相关操作"""
    if "user" not in test_data or "meeting" not in test_data:
        print_error("缺少必要信息", counter)
        return False
    
    test_user = test_data["user"]
    test_meeting = test_data["meeting"]
    
    print_test("创建邀请码")
    status_code, data = http_client.post(
        f"/meetings/{test_meeting.meeting_id}/invitations",
        headers=test_user.get_auth_header(),
        data={
            "expiration_hours": 24,
            "max_uses": 10
        }
    )
    
    if status_code in [200, 201] and "data" in data and "invite_code" in data["data"]:
        invite_code = data["data"]["invite_code"]
        test_data["invite_code"] = invite_code
        print_success(f"创建邀请码成功 (Code: {invite_code})", counter)
    else:
        print_error(f"创建邀请码失败 (HTTP {status_code})", counter)
        return False
    
    return True


def test_participant_operations():
    """测试参与者相关操作"""
    if "user" not in test_data or "meeting" not in test_data or "invite_code" not in test_data:
        print_error("缺少必要信息", counter)
        return False
    
    test_user = test_data["user"]
    test_meeting = test_data["meeting"]
    invite_code = test_data["invite_code"]
    
    print_test("加入会议")
    status_code, data = http_client.post(
        f"/meetings/{test_meeting.meeting_id}/join",
        headers=test_user.get_auth_header(),
        data={"invite_code": invite_code}
    )
    
    if status_code == 200:
        print_success("加入会议成功", counter)
    else:
        print_error(f"加入会议失败 (HTTP {status_code})", counter)
        return False
    
    print_test("获取参与者列表")
    status_code, data = http_client.get(
        f"/meetings/{test_meeting.meeting_id}/participants",
        headers=test_user.get_auth_header()
    )
    
    if status_code == 200:
        print_success("获取参与者列表成功", counter)
    else:
        print_error(f"获取参与者列表失败 (HTTP {status_code})", counter)
    
    return True


def test_chat_operations():
    """测试聊天相关操作"""
    if "user" not in test_data or "meeting" not in test_data:
        print_error("缺少必要信息", counter)
        return False
    
    test_user = test_data["user"]
    test_meeting = test_data["meeting"]
    
    print_test("发送消息")
    status_code, data = http_client.post(
        f"/meetings/{test_meeting.meeting_id}/messages",
        headers=test_user.get_auth_header(),
        data={
            "message_type": "text",
            "content": "Hello from refactored test!"
        }
    )
    
    if status_code in [200, 201]:
        if "data" in data and "id" in data["data"]:
            message_id = data["data"]["id"]
            test_data["message_id"] = message_id
            print_success(f"发送消息成功 (Message ID: {message_id})", counter)
        else:
            print_error("发送消息响应格式错误", counter)
            return False
    else:
        print_error(f"发送消息失败 (HTTP {status_code})", counter)
        return False
    
    print_test("获取消息列表")
    status_code, data = http_client.get(
        f"/meetings/{test_meeting.meeting_id}/messages?limit=10",
        headers=test_user.get_auth_header()
    )
    
    if status_code == 200:
        print_success("获取消息列表成功", counter)
    else:
        print_error(f"获取消息列表失败 (HTTP {status_code})", counter)
    
    if "message_id" in test_data:
        print_test("删除消息")
        status_code, _ = http_client.delete(
            f"/meetings/{test_meeting.meeting_id}/messages/{test_data['message_id']}",
            headers=test_user.get_auth_header()
        )
        
        if status_code == 200:
            print_success("删除消息成功", counter)
        else:
            print_error(f"删除消息失败 (HTTP {status_code})", counter)
    
    return True


def test_recording_operations():
    """测试录制相关操作"""
    if "user" not in test_data or "meeting" not in test_data:
        print_error("缺少必要信息", counter)
        return False
    
    test_user = test_data["user"]
    test_meeting = test_data["meeting"]
    
    print_test("获取录制列表")
    status_code, data = http_client.get(
        f"/meetings/{test_meeting.meeting_id}/recordings",
        headers=test_user.get_auth_header()
    )
    
    if status_code == 200:
        print_success("获取录制列表成功", counter)
    else:
        print_error(f"获取录制列表失败 (HTTP {status_code})", counter)
    
    return True


def main():
    """主测试流程"""
    print("=" * 60)
    print("  API 接口测试脚本（重构版）")
    print("=" * 60)
    print()
    
    # 执行测试
    test_user_operations()
    test_meeting_operations()
    test_invitation_operations()
    test_participant_operations()
    test_chat_operations()
    test_recording_operations()
    
    # 输出结果
    success = print_summary(counter)
    sys.exit(0 if success else 1)


if __name__ == "__main__":
    main()

